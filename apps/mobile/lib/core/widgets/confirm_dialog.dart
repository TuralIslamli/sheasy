import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/one_tap.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// The one look of every question: the main action, then a grey «Geri» of the
/// same size under it. For `showDialog<bool>`: pops true / false.
class ConfirmDialog extends StatelessWidget {
  const ConfirmDialog({
    super.key,
    required this.title,
    required this.confirm,
    this.body,
    this.destructive = true,
    this.busy = false,
    this.error,
    this.onConfirm,
  });

  final String title;
  final String? body;
  final String confirm;

  /// Red main button; false = the brand blue one.
  final bool destructive;

  /// The main action runs: a spinner on it, the dialog cannot be closed.
  final bool busy;
  final String? error;

  /// Null pops true.
  final FutureOr<void> Function()? onConfirm;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final fill = destructive ? AppStatusFill.error : t.accentFill;
    final onFill = destructive ? AppStatusFill.onFill : t.textOnAccent;
    // Closing it while it works would wipe the session with no way to Sign-in.
    return PopScope(
      canPop: !busy,
      child: Dialog(
        backgroundColor: t.bgSurface,
        insetPadding: const EdgeInsets.all(AppSpace.s6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.xl),
          side: BorderSide(color: t.borderDefault),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
              AppSpace.s5, AppSpace.s6, AppSpace.s5, AppSpace.s4),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Semantics(
              // As AlertDialog: TalkBack announces the question; VoiceOver
              // focuses the title anyway and would read it twice.
              namesRoute: Theme.of(context).platform != TargetPlatform.iOS,
              container: true,
              child: Text(title,
                  textAlign: TextAlign.center,
                  style: AppTextStyles.titleSm().copyWith(color: t.textPrimary)),
            ),
            if (body != null) ...[
              const SizedBox(height: AppSpace.s2),
              Text(body!,
                  textAlign: TextAlign.center,
                  style: AppTextStyles.bodySm().copyWith(color: t.textSecondary)),
            ],
            if (error != null) ...[
              const SizedBox(height: AppSpace.s3),
              Semantics(
                liveRegion: true,
                child: Text(error!,
                    textAlign: TextAlign.center,
                    style: AppTextStyles.labelSm().copyWith(color: t.statusError)),
              ),
            ],
            const SizedBox(height: AppSpace.s5),
            SizedBox(
              width: double.infinity,
              child: OneTap(
                onTap: onConfirm ?? () => Navigator.of(context).pop(true),
                builder: (onTap) => FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(AppSize.buttonHeight),
                    backgroundColor: fill,
                    foregroundColor: onFill,
                    disabledBackgroundColor: fill,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.lg)),
                  ),
                  onPressed: busy ? null : onTap,
                  child: busy
                      ? SizedBox.square(
                          dimension: 22,
                          child: CircularProgressIndicator(
                              strokeWidth: 2.5, color: onFill))
                      : Text(confirm,
                          textAlign: TextAlign.center,
                          style: AppTextStyles.buttonTitle()),
                ),
              ),
            ),
            const SizedBox(height: AppSpace.s2),
            SizedBox(
              width: double.infinity,
              child: OneTap(
                onTap: () => Navigator.of(context).pop(false),
                builder: (onTap) => FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(AppSize.buttonHeight),
                    backgroundColor: t.bgSurfaceRaised,
                    foregroundColor: t.textPrimary,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.lg)),
                  ),
                  onPressed: busy ? null : onTap,
                  child: Text(AppLocalizations.of(context).back,
                      textAlign: TextAlign.center,
                      style: AppTextStyles.buttonTitle()),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
