import 'package:flutter/material.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/widgets/confirm_dialog.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// D-226: a [ConfirmDialog] that runs [delete] itself. The spinner and the
/// error stay inside it. True when deleted; false when closed or not opened.
/// [goneIsDone]: `404 NOT_FOUND` means a retry after a lost answer (TECH-103).
Future<bool> showDeleteDialog(
  BuildContext context, {
  required String title,
  required String confirm,
  required Future<void> Function() delete,
  String? body,
  bool goneIsDone = false,
}) async {
  // Activated twice in one frame without a tap (screen reader, keyboard): the
  // Navigator blocks only pointers, and a dialog already covers [context].
  if (ModalRoute.isCurrentOf(context) == false) return false;
  final done = await showDialog<bool>(
    context: context,
    barrierLabel: AppLocalizations.of(context).close,
    builder: (_) => _DeleteDialog(
        title: title,
        body: body,
        confirm: confirm,
        delete: delete,
        goneIsDone: goneIsDone),
  );
  return done ?? false;
}

class _DeleteDialog extends StatefulWidget {
  const _DeleteDialog({
    required this.title,
    required this.body,
    required this.confirm,
    required this.delete,
    required this.goneIsDone,
  });

  final String title;
  final String? body;
  final String confirm;
  final Future<void> Function() delete;
  final bool goneIsDone;

  @override
  State<_DeleteDialog> createState() => _DeleteDialogState();
}

class _DeleteDialogState extends State<_DeleteDialog> {
  bool _busy = false;
  String? _error;

  Future<void> _run() async {
    if (_busy) return; // two taps in one frame
    final l = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.delete();
    } catch (e) {
      final gone =
          widget.goneIsDone && e is ApiError && e.status == 404 && e.isNotFound;
      if (!gone) {
        if (!mounted) return;
        setState(() {
          _busy = false;
          _error = switch (e) {
            ApiError(isOffline: true) => l.err_network,
            ApiError(code: 'RATE_LIMITED') => l.err_rate_limited,
            _ => l.error_generic,
          };
        });
        return;
      }
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) => ConfirmDialog(
        title: widget.title,
        body: widget.body,
        confirm: widget.confirm,
        busy: _busy,
        error: _error,
        onConfirm: _run,
      );
}
