import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Selected bottom-nav tab of [MainShell]. Lives apart from main_shell.dart
/// so tab screens can switch tabs without importing the shell (no import
/// cycle).
final mainTabIndexProvider = StateProvider<int>((_) => 0);
