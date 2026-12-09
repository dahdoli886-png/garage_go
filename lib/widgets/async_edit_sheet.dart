import 'package:flutter/material.dart';

import '../theme/garage_theme.dart';

/// Keeps the form's resources and submission state with the sheet route.
class AsyncEditSheet extends StatefulWidget {
  const AsyncEditSheet({
    super.key,
    required this.initialValues,
    required this.onSave,
    required this.successMessage,
    required this.failureMessage,
    required this.builder,
    this.closeOnError = false,
  });

  final List<String> initialValues;
  final Future<void> Function(List<String>) onSave;
  final String successMessage;
  final String failureMessage;
  final bool closeOnError;
  final Widget Function(
    BuildContext,
    List<TextEditingController>,
    VoidCallback submit,
    bool saving,
  )
  builder;

  @override
  State<AsyncEditSheet> createState() => _AsyncEditSheetState();
}

class _AsyncEditSheetState extends State<AsyncEditSheet> {
  late final _controllers = [
    for (final value in widget.initialValues)
      TextEditingController(text: value),
  ];
  bool _saving = false;

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    final route = ModalRoute.of(context);
    if (route == null || !route.isCurrent) return;
    final values = [
      for (final controller in _controllers) controller.text.trim(),
    ];
    setState(() => _saving = true);
    var success = false;
    try {
      await widget.onSave(values);
      success = true;
    } catch (_) {
      // Present the form-specific error without exposing backend details.
    }
    if (!mounted || !route.isActive) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(success ? widget.successMessage : widget.failureMessage),
        backgroundColor: success
            ? context.garageColors.successSurface
            : context.garageColors.errorSurface,
      ),
    );
    if (success || widget.closeOnError) {
      if (route.isCurrent) {
        route.navigator?.pop();
      } else {
        route.navigator?.removeRoute(route);
      }
      return;
    }
    setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, _controllers, _submit, _saving);
}
