import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import '../theme/garage_theme.dart';
import '../models/firestore_values.dart';
import '../widgets/async_edit_sheet.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class MyVehiclesScreen extends StatefulWidget {
  const MyVehiclesScreen({super.key});

  @override
  State<MyVehiclesScreen> createState() => _MyVehiclesScreenState();
}

class _MyVehiclesScreenState extends State<MyVehiclesScreen> {
  final User? user = FirebaseAuth.instance.currentUser;

  bool _vehicleEditorOpen = false;
  bool _vehicleSaving = false;

  Future<void> _showVehicleDialog({
    QueryDocumentSnapshot<Map<String, dynamic>>? vehicle,
  }) async {
    final uid = user?.uid;
    if (uid == null || _vehicleEditorOpen || _vehicleSaving) return;
    final formKey = GlobalKey<FormState>();
    final data = vehicle?.data();
    final year = data?['year'];
    _vehicleEditorOpen = true;
    try {
      await showModalBottomSheet(
        context: context,
        backgroundColor: context.garageColors.surface,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
        ),
        builder: (_) => AsyncEditSheet(
          initialValues: [
            firestoreString(data?['brand']) ?? '',
            firestoreString(data?['model']) ?? '',
            year is int ? year.toString() : firestoreString(year) ?? '',
            firestoreString(data?['plateNumber']) ?? '',
          ],
          successMessage: context.tr(
            vehicle == null ? 'vehicle_added' : 'vehicle_updated',
          ),
          failureMessage: context.tr('vehicle_save_failed'),
          onSave: (values) async {
            _vehicleSaving = true;
            try {
              if (FirebaseAuth.instance.currentUser?.uid != uid) {
                throw StateError('Session changed.');
              }
              final vehicles = FirebaseFirestore.instance
                  .collection('users')
                  .doc(uid)
                  .collection('vehicles');
              final fields = {
                'brand': values[0],
                'model': values[1],
                'year': values[2],
                'plateNumber': values[3],
              };
              if (vehicle == null) {
                await vehicles.add({
                  ...fields,
                  'createdAt': FieldValue.serverTimestamp(),
                });
              } else {
                await vehicles.doc(vehicle.id).update(fields);
              }
            } finally {
              _vehicleSaving = false;
            }
          },
          builder: (context, controllers, submit, isSaving) {
            final [
              brandController,
              modelController,
              yearController,
              plateController,
            ] = controllers;
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
                left: 24,
                right: 24,
                top: 24,
              ),
              child: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        context.tr(
                          vehicle == null
                              ? 'vehicle_add_title'
                              : 'vehicle_edit',
                        ),
                        style: TextStyle(
                          color: context.garageColors.textPrimary,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 24),

                      Row(
                        children: [
                          Expanded(
                            child: _buildTextField(
                              controller: brandController,
                              label: context.tr('vehicle_brand'),
                              maxLength: 150,
                              icon: Icons.directions_car_rounded,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: _buildTextField(
                              controller: modelController,
                              label: context.tr('vehicle_model'),
                              maxLength: 150,
                              icon: Icons.car_repair_rounded,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: _buildTextField(
                              controller: yearController,
                              label: context.tr('vehicle_year'),
                              maxLength: 4,
                              icon: Icons.calendar_today_rounded,
                              isNumber: true,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: _buildTextField(
                              controller: plateController,
                              label: context.tr('vehicle_plate'),
                              maxLength: 60,
                              icon: Icons.pin_rounded,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 30),

                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: context.garageColors.accentFill,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(15),
                            ),
                          ),
                          onPressed: isSaving
                              ? null
                              : () {
                                  if (formKey.currentState?.validate() ==
                                      true) {
                                    submit();
                                  }
                                },
                          child: isSaving
                              ? SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    color: context.garageColors.accent,
                                    strokeWidth: 2,
                                  ),
                                )
                              : Text(
                                  context.tr('vehicle_save'),
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      );
    } finally {
      _vehicleEditorOpen = false;
    }
  }

  // دالة لحذف سيارة
  Future<void> _deleteVehicle(String vehicleId) async {
    final uid = user?.uid;
    if (uid == null || FirebaseAuth.instance.currentUser?.uid != uid) return;
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('vehicles')
          .doc(vehicleId)
          .delete();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('ui_vehicle_deleted'.tr(context: context)),
            backgroundColor: context.garageColors.errorSurface,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'ui_could_not_delete_the_vehicle_try_again'.tr(context: context),
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.garageColors.background,
      appBar: AppBar(
        title: Text(
          'ui_my_vehicles'.tr(context: context),
          style: TextStyle(
            color: context.garageColors.textPrimary,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        // 🚀 زر الرجوع الذكي: يفحص إذا في شاشة سابقة للرجوع إليها
        leading: ModalRoute.of(context)?.canPop == true
            ? IconButton(
                icon: Icon(
                  Icons.arrow_back_ios_new_rounded,
                  color: context.garageColors.textPrimary,
                ),
                onPressed: () => Navigator.pop(context),
              )
            : null, // إذا كانت من الشريط السفلي، لا تظهر الزر
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('users')
            .doc(user?.uid)
            .collection('vehicles')
            .orderBy('createdAt', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Center(
              child: CircularProgressIndicator(
                color: context.garageColors.accent,
              ),
            );
          }

          if (snapshot.hasError) {
            return Center(
              child: Text(
                'ui_could_not_load_your_vehicles_check_your_conn'.tr(
                  context: context,
                ),
              ),
            );
          }
          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(30),
                    decoration: BoxDecoration(
                      color: context.garageColors.surface.withValues(
                        alpha: 0.5,
                      ),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.directions_car_rounded,
                      size: 80,
                      color: context.garageColors.outline,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'ui_no_vehicles_added_yet'.tr(context: context),
                    style: TextStyle(
                      color: context.garageColors.textPrimary,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'ui_add_a_vehicle_to_request_maintenance'.tr(
                      context: context,
                    ),
                    style: TextStyle(
                      color: context.garageColors.textSecondary,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 30),
                  ElevatedButton.icon(
                    onPressed: _showVehicleDialog,
                    icon: const Icon(Icons.add),
                    label: Text(
                      'ui_add_vehicle'.tr(context: context),
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: context.garageColors.accentFill,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 30,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }

          final vehicles = snapshot.data!.docs;

          return ListView.builder(
            padding: const EdgeInsets.all(20),
            itemCount: vehicles.length,
            itemBuilder: (context, index) {
              final vehicleData = vehicles[index].data();
              final vehicleId = vehicles[index].id;

              return Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: context.garageColors.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: context.garageColors.border),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: context.garageColors.iconSurface,
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: Icon(
                        Icons.directions_car_rounded,
                        color: context.garageColors.accent,
                        size: 30,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${vehicleData['brand']} ${vehicleData['model']}',
                            style: TextStyle(
                              color: context.garageColors.textPrimary,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Icon(
                                Icons.calendar_today_rounded,
                                color: context.garageColors.textSecondary,
                                size: 14,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                (vehicleData['year'] is int
                                        ? vehicleData['year'].toString()
                                        : firestoreString(
                                            vehicleData['year'],
                                          )) ??
                                    '',
                                style: TextStyle(
                                  color: context.garageColors.textSecondary,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(width: 16),
                              Icon(
                                Icons.pin_rounded,
                                color: context.garageColors.textSecondary,
                                size: 14,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  firestoreString(vehicleData['plateNumber']) ??
                                      '',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: context.garageColors.textSecondary,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: context.tr('vehicle_edit'),
                      icon: Icon(
                        Icons.edit_outlined,
                        color: context.garageColors.textSecondary,
                      ),
                      onPressed: () =>
                          _showVehicleDialog(vehicle: vehicles[index]),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        color: context.garageColors.error,
                      ),
                      onPressed: () => _deleteVehicle(vehicleId),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('users')
            .doc(user?.uid)
            .collection('vehicles')
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasData && snapshot.data!.docs.isNotEmpty) {
            return FloatingActionButton(
              backgroundColor: context.garageColors.accentFill,
              onPressed: _showVehicleDialog,
              child: const Icon(
                Icons.add_rounded,
                color: GarageColors.onAccent,
                size: 30,
              ),
            );
          }
          return const SizedBox.shrink();
        },
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required int maxLength,
    bool isNumber = false,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: isNumber ? TextInputType.number : TextInputType.text,
      style: TextStyle(color: context.garageColors.textPrimary),
      validator: (value) {
        final text = value?.trim() ?? '';
        if (text.isEmpty) return context.tr('vehicle_required');
        if (isNumber && !RegExp(r'^[0-9٠-٩۰-۹]{4}$').hasMatch(text)) {
          return context.tr('vehicle_invalid_year');
        }
        if (text.runes.length > maxLength) {
          return context.tr('vehicle_too_long', args: [maxLength.toString()]);
        }
        return null;
      },
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(
          color: context.garageColors.textSecondary,
          fontSize: 13,
        ),
        prefixIcon: Icon(
          icon,
          color: context.garageColors.textSecondary,
          size: 20,
        ),
        filled: true,
        fillColor: context.garageColors.surfaceRaised,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: BorderSide(
            color: context.garageColors.accent,
            width: 1.5,
          ),
        ),
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
      ),
    );
  }
}
