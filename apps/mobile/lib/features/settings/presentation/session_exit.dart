import 'package:flutter/material.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/widgets/message.dart';
import 'package:sheasy/features/auth/presentation/sign_in_screen.dart';

/// Opens Sign-in after the local session was wiped, with an optional toast
/// (`logout_all_done`, `account_deleted`). Callers wipe with a
/// [SessionNotifier] read before their first await, so the wipe happens even
/// if the screen is gone by then; only this navigation needs `mounted`.
void openSignIn(BuildContext context, {String? message}) {
  // «Geri al» of the account that is leaving (FB-13b).
  final messenger = ScaffoldMessenger.of(context)..clearSnackBars();
  // No `invalidate(meProvider)`: Home, still under Sign-in, would refetch it
  // without a token (401 → «session expired»); the next sign-in resets it.
  Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
    MaterialPageRoute<void>(builder: (_) => const SignInScreen()),
    (_) => false,
  );
  if (message != null) showMessage(messenger, message);
}
