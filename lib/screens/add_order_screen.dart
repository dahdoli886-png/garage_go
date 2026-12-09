import 'dart:io';
import '../widgets/workshop_rating_label.dart';
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import '../models/workshop_directory.dart';
import '../services/workshop_directory_service.dart';
import '../widgets/workshop_specialization_picker.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../models/firestore_values.dart';
import '../widgets/order_category_label.dart';
import '../theme/garage_theme.dart';
import 'package:image_picker/image_picker.dart';

import '../services/auth_service.dart';
import '../services/order_service.dart';
import 'my_vehicles_screen.dart';

class AddOrderScreen extends StatefulWidget {
  final String? initialWorkshopId;

  const AddOrderScreen({super.key, this.initialWorkshopId});

  @override
  State<AddOrderScreen> createState() => _AddOrderScreenState();
}

class _AddOrderScreenState extends State<AddOrderScreen> {
  final _formKey = GlobalKey<FormState>();

  final _issueController = TextEditingController();
  final _cityController = TextEditingController();
  final _streetController = TextEditingController();
  final _detailsController = TextEditingController();

  final _picker = ImagePicker();
  final _authService = AuthService();
  final _orderService = OrderService();

  final List<File> _vehiclePhotos = [];
  final Map<String, String> _uploadedPhotoUrls = {};

  late final Stream<List<WorkshopDirectoryEntry>> _workshopsStream;
  final _workshopFieldKey = GlobalKey<FormFieldState<String>>();

  bool _remotePickup = false;
  bool _isLoading = false;

  String _selectedCategory = orderCategories.keys.first;
  QueryDocumentSnapshot<Map<String, dynamic>>? _selectedVehicle;
  String? _selectedWorkshopId;

  File? _issueImage;
  String? _uploadedIssuePath;
  String? _uploadedIssueUrl;

  @override
  void initState() {
    super.initState();

    _selectedWorkshopId = widget.initialWorkshopId;

    _workshopsStream = WorkshopDirectoryService().watchApproved();
  }

  @override
  void dispose() {
    _issueController.dispose();
    _cityController.dispose();
    _streetController.dispose();
    _detailsController.dispose();
    super.dispose();
  }

  void _showMessage(String message, {bool error = true}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error
            ? context.garageColors.errorSurface
            : context.garageColors.successSurface,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  InputDecoration _inputDecoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(color: context.garageColors.textSecondary),
      prefixIcon: Icon(icon, color: context.garageColors.warning),
      filled: true,
      fillColor: context.garageColors.surfaceRaised,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: context.garageColors.outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: context.garageColors.warning, width: 2),
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 12),
      child: Text(
        title,
        style: TextStyle(
          color: context.garageColors.textPrimary,
          fontSize: 16,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _addressField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    bool requiredField = true,
    int maxLines = 1,
  }) {
    return TextFormField(
      controller: controller,
      enabled: !_isLoading,
      maxLines: maxLines,
      style: TextStyle(color: context.garageColors.textPrimary),
      decoration: _inputDecoration(label, icon),
      validator: (value) {
        if (requiredField && (value == null || value.trim().isEmpty)) {
          return 'ui_required'.tr(context: context);
        }
        return null;
      },
    );
  }

  Future<void> _pickIssueImage() async {
    if (_isLoading) return;

    try {
      final image = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 70,
      );

      if (image == null || !mounted) return;

      setState(() {
        _issueImage = File(image.path);
        _uploadedIssuePath = null;
        _uploadedIssueUrl = null;
      });
    } catch (_) {
      _showMessage('ui_could_not_select_the_issue_photo'.tr(context: context));
    }
  }

  Future<void> _pickVehiclePhotos() async {
    if (_isLoading) return;

    try {
      if (_vehiclePhotos.length >= 6) {
        _showMessage('ui_you_can_add_up_to_six_photos'.tr(context: context));
        return;
      }

      final selected = await _picker.pickMultiImage(imageQuality: 70);

      if (!mounted || selected.isEmpty) return;

      final remaining = 6 - _vehiclePhotos.length;

      final existingPaths = _vehiclePhotos.map((file) => file.path).toSet();

      final additions = <File>[];

      for (final image in selected) {
        if (!existingPaths.add(image.path)) continue;

        if (additions.length >= remaining) break;

        additions.add(File(image.path));
      }

      setState(() {
        _vehiclePhotos.addAll(additions);
      });

      if (selected.length > remaining) {
        _showMessage(
          'ui_you_have_reached_the_photo_limit'.tr(context: context),
        );
      }
    } catch (_) {
      _showMessage('ui_could_not_select_vehicle_photos'.tr(context: context));
    }
  }

  Widget _workshopSelector() {
    return StreamBuilder<List<WorkshopDirectoryEntry>>(
      stream: _workshopsStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Text(
            context.tr('directory_load_error'),
            style: TextStyle(color: context.garageColors.error),
          );
        }
        if (!snapshot.hasData) {
          return Center(
            child: CircularProgressIndicator(
              color: context.garageColors.warning,
            ),
          );
        }
        final workshops = snapshot.data!;
        if (workshops.isEmpty) {
          return Text(
            context.tr('directory_empty'),
            style: TextStyle(color: context.garageColors.textSecondary),
          );
        }
        final selected = WorkshopDirectoryEntry.selection(
          workshops,
          _selectedWorkshopId,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButtonFormField<String>(
              key: _workshopFieldKey,
              initialValue: selected?.id,
              isExpanded: true,
              dropdownColor: context.garageColors.background,
              style: TextStyle(color: context.garageColors.textPrimary),
              decoration: _inputDecoration(
                context.tr('directory_selected_workshop'),
                Icons.store_rounded,
              ),
              items: [
                for (final workshop in workshops)
                  DropdownMenuItem(
                    value: workshop.id,
                    child: Text(
                      workshop.displayName,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: _isLoading
                  ? null
                  : (value) {
                      setState(() => _selectedWorkshopId = value);
                    },
              validator: (value) =>
                  WorkshopDirectoryEntry.selection(workshops, value) == null
                  ? context.tr('directory_select_required')
                  : null,
            ),
            if (selected != null) ...[
              const SizedBox(height: 8),
              WorkshopRatingLabel(workshop: selected),
              WorkshopSpecializationLabels(
                specializations: selected.specializations,
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _vehicleSelector() {
    final uid = FirebaseAuth.instance.currentUser?.uid;

    if (uid == null) {
      return Text(
        'ui_sign_in_to_continue'.tr(context: context),
        style: TextStyle(color: context.garageColors.error),
      );
    }

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('vehicles')
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Text(
            'ui_could_not_load_your_vehicles'.tr(context: context),
            style: TextStyle(color: context.garageColors.error),
          );
        }

        if (!snapshot.hasData) {
          return Center(
            child: CircularProgressIndicator(
              color: context.garageColors.warning,
            ),
          );
        }

        final vehicles = snapshot.data!.docs;

        if (vehicles.isEmpty) {
          return Row(
            children: [
              Expanded(
                child: Text(
                  'ui_no_vehicles_added_yet_2'.tr(context: context),
                  style: TextStyle(color: context.garageColors.textSecondary),
                ),
              ),
              TextButton(
                onPressed: _isLoading
                    ? null
                    : () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const MyVehiclesScreen(),
                          ),
                        );
                      },
                child: Text(
                  'ui_add_vehicle'.tr(context: context),
                  style: TextStyle(color: context.garageColors.warning),
                ),
              ),
            ],
          );
        }

        final selectedId = _selectedVehicle?.id;
        final validSelection = vehicles.any((doc) => doc.id == selectedId);

        return DropdownButtonFormField<String>(
          key: ValueKey('vehicle_${validSelection ? selectedId : ""}'),
          initialValue: validSelection ? selectedId : null,
          isExpanded: true,
          dropdownColor: context.garageColors.background,
          style: TextStyle(color: context.garageColors.textPrimary),
          decoration: _inputDecoration(
            'ui_choose_a_vehicle'.tr(context: context),
            Icons.directions_car_rounded,
          ),
          hint: Text(
            'ui_select_your_vehicle'.tr(context: context),
            style: TextStyle(color: context.garageColors.textSecondary),
          ),
          items: vehicles.map((doc) {
            final data = doc.data();
            final name =
                '${data['brand']} ${data['model']} (${data['plateNumber']})';
            return DropdownMenuItem<String>(
              value: doc.id,
              child: Text(name, overflow: TextOverflow.ellipsis),
            );
          }).toList(),
          onChanged: _isLoading
              ? null
              : (value) {
                  setState(() {
                    _selectedVehicle = value == null
                        ? null
                        : vehicles.firstWhere((doc) => doc.id == value);
                  });
                },
          validator: (value) {
            return value == null
                ? 'ui_choose_a_vehicle_2'.tr(context: context)
                : null;
          },
        );
      },
    );
  }

  Widget _issueImagePicker() {
    return GestureDetector(
      onTap: _isLoading ? null : _pickIssueImage,
      child: Container(
        width: double.infinity,
        height: 120,
        decoration: BoxDecoration(
          color: context.garageColors.surfaceRaised.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: _issueImage == null
                ? context.garageColors.outline
                : context.garageColors.warning,
          ),
        ),
        child: _issueImage != null
            ? ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: Image.file(_issueImage!, fit: BoxFit.cover),
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.add_a_photo_rounded,
                    color: context.garageColors.warning,
                    size: 32,
                  ),
                  SizedBox(height: 8),
                  Text(
                    'ui_attach_an_issue_photo'.tr(context: context),
                    style: TextStyle(color: context.garageColors.textSecondary),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _pickupToggle() {
    return GestureDetector(
      onTap: _isLoading
          ? null
          : () {
              setState(() {
                _remotePickup = !_remotePickup;
              });
            },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: _remotePickup
              ? context.garageColors.warning.withValues(alpha: 0.15)
              : context.garageColors.surfaceRaised.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: _remotePickup
                ? context.garageColors.warning
                : Colors.transparent,
            width: 2,
          ),
        ),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: _remotePickup
                  ? context.garageColors.warning
                  : context.garageColors.background,
              child: Icon(
                Icons.delivery_dining_rounded,
                color: _remotePickup
                    ? GarageColors.onAccent
                    : context.garageColors.textPrimary,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'ui_pickup_from_my_location'.tr(context: context),
                    style: TextStyle(
                      color: context.garageColors.textPrimary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 5),
                  Text(
                    'ui_a_driver_will_collect_your_vehicle'.tr(
                      context: context,
                    ),
                    style: TextStyle(
                      color: context.garageColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            if (_remotePickup)
              Icon(
                Icons.check_circle_rounded,
                color: context.garageColors.warning,
              ),
          ],
        ),
      ),
    );
  }

  Widget _pickupFields() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('ui_pickup_address'.tr(context: context)),

        _addressField(
          controller: _cityController,
          label: 'ui_city_or_area'.tr(context: context),
          icon: Icons.location_city_rounded,
        ),

        const SizedBox(height: 12),

        _addressField(
          controller: _streetController,
          label: 'ui_street'.tr(context: context),
          icon: Icons.signpost_rounded,
        ),

        const SizedBox(height: 12),

        _addressField(
          controller: _detailsController,
          label: 'ui_additional_details_or_landmark'.tr(context: context),
          icon: Icons.edit_location_alt_rounded,
          requiredField: false,
          maxLines: 2,
        ),

        _sectionTitle('ui_vehicle_photos_for_this_order'.tr(context: context)),

        Text(
          context.tr(
            'ui_pickup_photo_count',
            args: ['${_vehiclePhotos.length}'],
          ),
          style: TextStyle(
            color: context.garageColors.textSecondary,
            fontSize: 13,
          ),
        ),

        const SizedBox(height: 12),

        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _isLoading || _vehiclePhotos.length >= 6
                ? null
                : _pickVehiclePhotos,
            icon: const Icon(Icons.add_photo_alternate_rounded),
            label: Text('ui_choose_vehicle_photos'.tr(context: context)),
            style: OutlinedButton.styleFrom(
              foregroundColor: context.garageColors.warning,
              side: BorderSide(color: context.garageColors.warning),
              padding: const EdgeInsets.all(16),
            ),
          ),
        ),

        if (_vehiclePhotos.isNotEmpty) ...[
          const SizedBox(height: 14),

          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: _vehiclePhotos.map((photo) {
              return SizedBox(
                width: 105,
                height: 105,
                child: Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.file(
                        photo,
                        width: 105,
                        height: 105,
                        fit: BoxFit.cover,
                      ),
                    ),
                    Positioned(
                      top: 0,
                      right: 0,
                      child: IconButton(
                        onPressed: _isLoading
                            ? null
                            : () {
                                setState(() {
                                  _vehiclePhotos.remove(photo);
                                  _uploadedPhotoUrls.remove(photo.path);
                                });
                              },
                        icon: Icon(
                          Icons.cancel,
                          color: context.garageColors.error,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      ],
    );
  }

  Future<void> _submitOrder() async {
    if (_isLoading) return;

    if (!_formKey.currentState!.validate()) return;

    final currentUser = FirebaseAuth.instance.currentUser;

    if (currentUser == null) {
      _showMessage('ui_sign_in_again'.tr(context: context));
      return;
    }

    final workshopId = _selectedWorkshopId;
    final vehicle = _selectedVehicle;

    if (workshopId == null ||
        _workshopFieldKey.currentState?.value != workshopId) {
      _showMessage(context.tr('directory_select_required'));
      return;
    }

    if (vehicle == null) {
      _showMessage('ui_choose_a_vehicle_first'.tr(context: context));
      return;
    }

    final remotePickup = _remotePickup;

    final city = _cityController.text.trim();
    final street = _streetController.text.trim();
    final details = _detailsController.text.trim();
    final description = _issueController.text.trim();

    final photos = List<File>.from(_vehiclePhotos);
    final issueImage = _issueImage;
    final category = _selectedCategory;

    if (remotePickup) {
      if (city.isEmpty || street.isEmpty) {
        _showMessage(
          'ui_enter_a_city_or_area_and_street_for_pickup'.tr(context: context),
        );
        return;
      }

      if (photos.length < 2 || photos.length > 6) {
        _showMessage(
          'ui_choose_two_to_six_vehicle_photos'.tr(context: context),
        );
        return;
      }
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser.uid)
          .get();

      final rawName = userDoc.data()?['name'];

      final customerName = rawName is String && rawName.trim().isNotEmpty
          ? rawName.trim()
          : 'عميل مجهول';

      final vehicleData = vehicle.data();
      final carBrand = firestoreString(vehicleData['brand']) ?? 'غير محدد';
      final carModel =
          "$carBrand ${vehicleData['model']} (${vehicleData['plateNumber']})";

      String issueImageUrl = '';

      if (issueImage != null) {
        if (_uploadedIssuePath == issueImage.path &&
            _uploadedIssueUrl != null) {
          issueImageUrl = _uploadedIssueUrl!;
        } else {
          issueImageUrl = await _authService.uploadImage(
            issueImage,
            'order_issues',
            currentUser.uid,
          );

          _validateUrl(issueImageUrl);

          _uploadedIssuePath = issueImage.path;
          _uploadedIssueUrl = issueImageUrl;
        }

        _validateUrl(issueImageUrl);
      }

      final vehicleUrls = <String>[];

      if (remotePickup) {
        for (final photo in photos) {
          var url = _uploadedPhotoUrls[photo.path];

          if (url == null) {
            url = await _authService.uploadImage(
              photo,
              'vehicle_pickup',
              currentUser.uid,
            );

            _validateUrl(url);

            _uploadedPhotoUrls[photo.path] = url;
          }

          _validateUrl(url);
          vehicleUrls.add(url);
        }
      }

      await _orderService.addOrder(
        customerName: customerName,
        carBrand: carBrand,
        carModel: carModel,
        vehicleId: vehicle.id,
        faultType: category,
        issueDescription: description,
        remotePickup: remotePickup,
        workshopId: workshopId,
        issueImageUrl: issueImageUrl,
        pickupAddress: remotePickup
            ? {
                'cityArea': city,
                'street': street,
                if (details.isNotEmpty) 'additionalDetails': details,
              }
            : null,
        vehiclePhotoUrls: remotePickup ? vehicleUrls : const [],
      );

      if (!mounted) return;

      _showMessage(
        'ui_order_sent_awaiting_workshop_acceptance'.tr(context: context),
        error: false,
      );

      Navigator.pop(context);
    } on WorkshopWorkflowException catch (e) {
      _showMessage(e.localizedMessage);
    } catch (_) {
      _showMessage(
        'ui_could_not_send_the_order_check_your_connecti'.tr(context: context),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _validateUrl(String value) {
    final uri = Uri.tryParse(value.trim());

    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      throw WorkshopWorkflowException(
        'ui_could_not_upload_a_photo'.tr(context: context),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.garageColors.background,
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.only(
              top: 60,
              left: 20,
              right: 20,
              bottom: 30,
            ),
            decoration: BoxDecoration(
              color: context.garageColors.background,
              borderRadius: BorderRadius.only(
                bottomLeft: Radius.circular(40),
                bottomRight: Radius.circular(40),
              ),
            ),
            child: Row(
              children: [
                IconButton(
                  onPressed: _isLoading ? null : () => Navigator.pop(context),
                  icon: Icon(
                    Icons.arrow_back_ios_new_rounded,
                    color: context.garageColors.textPrimary,
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ui_maintenance_request'.tr(context: context),
                        style: TextStyle(
                          color: context.garageColors.textPrimary,
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'ui_describe_your_vehicle_issue'.tr(context: context),
                        style: TextStyle(
                          color: context.garageColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              physics: const BouncingScrollPhysics(),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _workshopSelector(),

                    _sectionTitle('ui_service_needed'.tr(context: context)),

                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: orderCategories.keys.map((category) {
                          final selected = _selectedCategory == category;

                          return Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: ChoiceChip(
                              label: Text(
                                orderCategoryLabel(context, category),
                                style: TextStyle(
                                  color: selected
                                      ? GarageColors.onAccent
                                      : context.garageColors.textSecondary,
                                ),
                              ),
                              selected: selected,
                              selectedColor: context.garageColors.warning,
                              backgroundColor:
                                  context.garageColors.surfaceRaised,
                              side: BorderSide.none,
                              onSelected: _isLoading
                                  ? null
                                  : (value) {
                                      if (value) {
                                        setState(() {
                                          _selectedCategory = category;
                                        });
                                      }
                                    },
                            ),
                          );
                        }).toList(),
                      ),
                    ),

                    _sectionTitle('ui_choose_a_vehicle'.tr(context: context)),
                    _vehicleSelector(),

                    _sectionTitle('tracking_issue'.tr()),

                    TextFormField(
                      controller: _issueController,
                      enabled: !_isLoading,
                      maxLines: 3,
                      style: TextStyle(color: context.garageColors.textPrimary),
                      decoration: _inputDecoration(
                        'ui_describe_the_issue'.tr(context: context),
                        Icons.handyman_rounded,
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'ui_required'.tr(context: context);
                        }
                        return null;
                      },
                    ),

                    _sectionTitle(
                      'ui_attach_an_issue_photo_optional'.tr(context: context),
                    ),

                    _issueImagePicker(),

                    _sectionTitle('tracking_pickup_service'.tr()),

                    _pickupToggle(),

                    // حقول العنوان والصور تظهر هنا
                    // فقط عند تفعيل الاستلام.
                    if (_remotePickup) _pickupFields(),

                    const SizedBox(height: 36),

                    SizedBox(
                      width: double.infinity,
                      height: 60,
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _submitOrder,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: context.garageColors.accentFill,
                          foregroundColor: GarageColors.onAccent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                        ),
                        child: _isLoading
                            ? CircularProgressIndicator(
                                color: context.garageColors.accent,
                              )
                            : Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    'ui_confirm_and_send_order'.tr(
                                      context: context,
                                    ),
                                    style: TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  SizedBox(width: 12),
                                  Icon(Icons.send_rounded),
                                ],
                              ),
                      ),
                    ),

                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
