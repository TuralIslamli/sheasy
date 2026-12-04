import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:sheasy/app.dart';
import 'package:sheasy/core/storage/session_store.dart';
import 'package:sheasy/core/time/baku_time.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // UI-20 rule 3: no debug output at all in release builds.
  if (kReleaseMode) debugPrint = (String? message, {int? wrapWidth}) {};
  initBakuTime();
  await Hive.initFlutter();
  await clearSecureStorageOnFreshInstall();
  runApp(const ProviderScope(child: SheasyApp()));
}
