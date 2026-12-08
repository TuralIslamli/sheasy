import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens `tel:` (clients, schedule conflicts); replaced in tests.
final telLauncherProvider = Provider<Future<bool> Function(Uri)>(
    (ref) => (uri) => launchUrl(uri));

/// Opens a link with an explicit mode (WhatsApp `https://wa.me/…` in the
/// external app); replaced in tests.
final externalLauncherProvider =
    Provider<Future<bool> Function(Uri, LaunchMode)>(
        (ref) => (uri, mode) => launchUrl(uri, mode: mode));
