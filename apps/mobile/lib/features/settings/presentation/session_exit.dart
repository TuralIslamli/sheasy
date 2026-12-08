import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/features/auth/presentation/sign_in_screen.dart';

/// Ends the local session and opens Sign-in, with an optional toast
/// (`logout_all_done`, `account_deleted`). [forgetEmail]: account deletion.
Future<void> leaveToSignIn(
  BuildContext context,
  WidgetRef ref, {
  String? message,
  bool forgetEmail = false,
}) async {
  final nav = Navigator.of(context, rootNavigator: true);
  final messenger = ScaffoldMessenger.of(context);
  await ref.read(sessionProvider.notifier).signOutLocally(forgetEmail: forgetEmail);
  ref.invalidate(meProvider);
  nav.pushAndRemoveUntil(
    MaterialPageRoute<void>(builder: (_) => const SignInScreen()),
    (_) => false,
  );
  if (message != null) messenger.showSnackBar(SnackBar(content: Text(message)));
}
