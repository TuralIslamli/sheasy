import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/features/settings/data/account_repository.dart';

final accountRepositoryProvider = Provider<AccountRepository>(
    (ref) => AccountRepository(ref.watch(apiClientProvider)));

/// Where «Köhnə e-poçta girişiniz yoxdur?» points (same value as backend config).
const supportEmail =
    String.fromEnvironment('SUPPORT_EMAIL', defaultValue: 'support@sheasy.az');
