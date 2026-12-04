import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/features/services/data/services_repository.dart';

final servicesRepositoryProvider = Provider<ServicesRepository>(
    (ref) => ServicesRepository(ref.watch(apiClientProvider)));

/// All non-deleted services, `createdAt` ascending (server order).
final servicesProvider = FutureProvider.autoDispose<List<Service>>(
    (ref) => ref.watch(servicesRepositoryProvider).list());
