import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/firestore_values.dart';
import '../services/admin_service.dart';
import '../theme/garage_theme.dart';
import '../widgets/app_language.dart';

enum _AdminTab { requests, workshops, customers }

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key, required this.onSignOut});

  final VoidCallback onSignOut;

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  final _service = AdminService();
  late final _workshops = _service.watchUsers('workshop');
  late final _customers = _service.watchUsers('customer');
  var _tab = _AdminTab.requests;
  var _query = '';
  var _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    var message = 'admin_done';
    try {
      await action();
    } on AdminActionException catch (e) {
      message = e.key;
    } catch (_) {
      message = 'admin_error';
    }
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message.tr(context: context))));
  }

  Future<void> _confirm(String titleKey, Future<void> Function() action) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(titleKey.tr(context: context)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text('admin_cancel'.tr(context: context)),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text('admin_confirm'.tr(context: context)),
          ),
        ],
      ),
    );
    if (accepted == true && mounted) await _run(action);
  }

  Future<void> _openImage(String url) async {
    final opened = await launchUrl(Uri.parse(url));
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('admin_error'.tr(context: context))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.garageColors;
    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: Text('admin_title'.tr(context: context)),
        actions: [
          const AppLanguageButton(),
          IconButton(
            tooltip: 'driver_sign_out'.tr(context: context),
            onPressed: widget.onSignOut,
            icon: const Icon(Icons.logout),
          ),
        ],
        bottom: _busy
            ? const PreferredSize(
                preferredSize: Size.fromHeight(4),
                child: LinearProgressIndicator(),
              )
            : null,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              onChanged: (value) =>
                  setState(() => _query = value.trim().toLowerCase()),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: 'admin_search'.tr(context: context),
              ),
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              key: ValueKey(_tab == _AdminTab.customers),
              stream: _tab == _AdminTab.customers ? _customers : _workshops,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(child: Text('admin_error'.tr(context: context)));
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final docs = snapshot.data!.docs.where((doc) {
                  final data = doc.data();
                  if (_tab == _AdminTab.requests &&
                      _status(data) != 'pending') {
                    return false;
                  }
                  return '${data['name']} ${data['email']} ${data['phone']}'
                      .toLowerCase()
                      .contains(_query);
                }).toList();
                if (docs.isEmpty) {
                  return Center(child: Text('admin_empty'.tr(context: context)));
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: docs.length,
                  itemBuilder: (context, index) => _userCard(docs[index]),
                );
              },
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab.index,
        onDestinationSelected: (index) =>
            setState(() => _tab = _AdminTab.values[index]),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.pending_actions),
            label: 'admin_requests'.tr(context: context),
          ),
          NavigationDestination(
            icon: const Icon(Icons.handyman),
            label: 'admin_workshops'.tr(context: context),
          ),
          NavigationDestination(
            icon: const Icon(Icons.people),
            label: 'admin_customers'.tr(context: context),
          ),
        ],
      ),
    );
  }

  /// A workshop without a status has not been reviewed yet.
  String _status(Map<String, dynamic> data) =>
      firestoreString(data['status']) ?? 'pending';

  Widget _userCard(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    final colors = context.garageColors;
    final workshop = data['role'] == 'workshop';
    final blocked = data['isBlocked'] == true;
    final status = _status(data);
    final license = firestoreImageUrl(data['licenseImageUrl']);
    final shop = firestoreImageUrl(data['shopImageUrl']);

    return Card(
      key: ValueKey(doc.id),
      color: colors.surface,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              firestoreString(data['name']) ?? '-',
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(firestoreString(data['email']) ?? '-'),
            Text(firestoreString(data['phone']) ?? '-'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                if (workshop)
                  Chip(
                    label: Text('admin_status_$status'.tr(context: context)),
                  ),
                if (blocked)
                  Chip(
                    backgroundColor: colors.errorSurface,
                    label: Text('admin_blocked'.tr(context: context)),
                  ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                if (license != null)
                  TextButton(
                    onPressed: () => _openImage(license),
                    child: Text('admin_license'.tr(context: context)),
                  ),
                if (shop != null)
                  TextButton(
                    onPressed: () => _openImage(shop),
                    child: Text('admin_storefront'.tr(context: context)),
                  ),
                if (workshop && !blocked)
                  FilledButton(
                    onPressed: _busy
                        ? null
                        : () => _run(
                            () => _service.setWorkshopStatus(
                              doc.id,
                              'approved',
                            ),
                          ),
                    child: Text(
                      (status == 'approved'
                              ? 'admin_republish'
                              : 'admin_approve')
                          .tr(context: context),
                    ),
                  ),
                if (workshop && status != 'rejected')
                  OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () => _confirm(
                            'admin_confirm_reject',
                            () => _service.setWorkshopStatus(
                              doc.id,
                              'rejected',
                            ),
                          ),
                    child: Text('admin_reject'.tr(context: context)),
                  ),
                OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : () => _confirm(
                          blocked
                              ? 'admin_confirm_unblock'
                              : 'admin_confirm_block',
                          () => _service.setBlocked(doc.id, !blocked),
                        ),
                  icon: Icon(blocked ? Icons.lock_open : Icons.block),
                  label: Text(
                    (blocked ? 'admin_unblock' : 'admin_block').tr(
                      context: context,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
