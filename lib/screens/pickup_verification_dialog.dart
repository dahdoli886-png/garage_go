import 'dart:io';
import 'dart:typed_data';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/auth_service.dart';
import '../services/pickup_verification_service.dart';
import '../theme/garage_theme.dart';

class PickupVerificationDialog extends StatefulWidget {
  const PickupVerificationDialog({
    super.key,
    required this.orderId,
    required this.condition,
  });

  final String orderId;
  final PickupCondition condition;

  @override
  State<PickupVerificationDialog> createState() =>
      _PickupVerificationDialogState();
}

class _PickupVerificationDialogState extends State<PickupVerificationDialog> {
  final _picker = ImagePicker();
  final _notes = TextEditingController();
  final _photos = <({XFile file, Uint8List preview})>[];
  final _uploads = <String, String>{};
  bool _capturing = false;
  bool _submitting = false;
  String? _errorKey;

  bool get _needsEvidence => widget.condition == PickupCondition.nonMatching;
  bool get _photoLimitReached =>
      _photos.length >= PickupVerification.maximumDiscrepancyPhotos;

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _capturePhoto() async {
    if (_capturing || _submitting || _photoLimitReached) return;
    setState(() {
      _capturing = true;
      _errorKey = null;
    });
    try {
      final photo = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (photo == null || !mounted) return;
      final preview = await photo.readAsBytes();
      if (mounted) setState(() => _photos.add((file: photo, preview: preview)));
    } catch (_) {
      if (mounted) setState(() => _errorKey = 'pickup_camera_failed');
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
  }

  Future<void> _submit() async {
    if (_submitting ||
        _capturing ||
        (_needsEvidence && _photos.isEmpty) ||
        _photos.length > PickupVerification.maximumDiscrepancyPhotos) {
      return;
    }
    setState(() {
      _submitting = true;
      _errorKey = null;
    });
    try {
      final auth = AuthService();
      final uid = auth.currentUser?.uid;
      if (uid == null) {
        throw const PickupVerificationException('pickup_action_unavailable');
      }
      final urls = <String>[];
      for (final photo in _photos) {
        final path = photo.file.path;
        final url =
            _uploads[path] ??
            await auth.uploadImage(
              File(path),
              'pickup_discrepancies/${widget.orderId}',
              uid,
            );
        _uploads[path] = url;
        urls.add(url);
      }
      if (!mounted || auth.currentUser?.uid != uid) return;
      await PickupVerificationService().submitVerification(
        orderId: widget.orderId,
        condition: widget.condition,
        discrepancyPhotoUrls: urls,
        notes: _notes.text,
      );
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorKey = error is PickupVerificationException
            ? error.messageKey
            : 'pickup_verification_failed';
      });
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_submitting && !_capturing,
    child: AlertDialog(
      backgroundColor: context.garageColors.surface,
      scrollable: true,
      title: Text(
        context.tr(
          _needsEvidence
              ? 'pickup_condition_non_matching'
              : 'pickup_condition_matching',
        ),
        style: TextStyle(color: context.garageColors.textPrimary),
      ),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            context.tr(
              _needsEvidence
                  ? 'pickup_discrepancy_required'
                  : 'pickup_confirm_matching',
            ),
            style: TextStyle(color: context.garageColors.textSecondary),
          ),
          if (_needsEvidence) ...[
            const SizedBox(height: 12),
            if (_photos.isNotEmpty)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final photo in _photos)
                    Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.memory(
                            photo.preview,
                            width: 92,
                            height: 92,
                            fit: BoxFit.cover,
                          ),
                        ),
                        PositionedDirectional(
                          top: 0,
                          end: 0,
                          child: IconButton(
                            tooltip: context.tr('pickup_remove_photo'),
                            style: IconButton.styleFrom(
                              backgroundColor: context.garageColors.background,
                              foregroundColor: context.garageColors.textPrimary,
                            ),
                            onPressed: _submitting || _capturing
                                ? null
                                : () => setState(() {
                                    _photos.remove(photo);
                                    _uploads.remove(photo.file.path);
                                  }),
                            icon: const Icon(Icons.close, size: 18),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            OutlinedButton.icon(
              onPressed: _submitting || _capturing || _photoLimitReached
                  ? null
                  : _capturePhoto,
              style: OutlinedButton.styleFrom(
                foregroundColor: context.garageColors.accent,
              ),
              icon: const Icon(Icons.photo_camera_outlined),
              label: Text(context.tr('pickup_capture_photo')),
            ),
            if (_photoLimitReached)
              Text(context.tr('pickup_discrepancy_limit')),
            TextField(
              controller: _notes,
              enabled: !_submitting,
              minLines: 2,
              maxLines: 4,
              style: TextStyle(color: context.garageColors.textPrimary),
              decoration: InputDecoration(
                labelText: context.tr('pickup_optional_notes'),
                labelStyle: TextStyle(
                  color: context.garageColors.textSecondary,
                ),
              ),
            ),
          ],
          if (_errorKey case final key?)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                context.tr(key),
                style: TextStyle(color: context.garageColors.accent),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _submitting || _capturing
              ? null
              : () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: context.garageColors.accentFill,
            foregroundColor: context.garageColors.background,
          ),
          onPressed:
              _submitting || _capturing || (_needsEvidence && _photos.isEmpty)
              ? null
              : _submit,
          child: _submitting
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(context.tr('pickup_submit_verification')),
        ),
      ],
    ),
  );
}
