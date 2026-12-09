import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../models/workshop_directory.dart';
import '../widgets/workshop_specialization_picker.dart';

class WorkshopSpecializationsScreen extends StatefulWidget {
  const WorkshopSpecializationsScreen({super.key, required this.workshopId});
  final String workshopId;

  @override
  State<WorkshopSpecializationsScreen> createState() =>
      _WorkshopSpecializationsScreenState();
}

class _WorkshopSpecializationsScreenState
    extends State<WorkshopSpecializationsScreen> {
  late final _profile = FirebaseFirestore.instance
      .collection('users')
      .doc(widget.workshopId);
  late final _profileStream = _profile.snapshots();
  Set<WorkshopSpecialization>? _draft;
  bool _saving = false;

  Future<void> _save() async {
    final draft = _draft;
    if (draft == null ||
        _saving ||
        FirebaseAuth.instance.currentUser?.uid != widget.workshopId) {
      return;
    }
    setState(() => _saving = true);
    var message = 'directory_specializations_saved';
    try {
      await _profile.update({
        'specializationIds': WorkshopSpecialization.ids(draft),
      });
      if (mounted) setState(() => _draft = null);
    } catch (_) {
      message = 'directory_specializations_error';
    } finally {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(context.tr(message))));
      }
    }
  }

  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
    stream: _profileStream,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Center(child: Text(context.tr('directory_profile_error')));
      }
      if (!snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final data = snapshot.data?.data();
      if (data == null || data['role'] != 'workshop') {
        return Center(child: Text(context.tr('directory_profile_error')));
      }
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            context.tr('directory_specializations'),
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          Text(context.tr('directory_specializations_hint')),
          const SizedBox(height: 16),
          WorkshopSpecializationPicker(
            selected:
                _draft ??
                WorkshopSpecialization.read(data['specializationIds']).toSet(),
            onChanged: _saving ? null : (next) => setState(() => _draft = next),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _saving || _draft == null ? null : _save,
            icon: _saving
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save_outlined),
            label: Text(context.tr('directory_specializations_save')),
          ),
        ],
      );
    },
  );
}
