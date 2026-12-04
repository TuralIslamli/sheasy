import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/features/onboarding/data/onboarding_repository.dart';

final onboardingRepositoryProvider = Provider<OnboardingRepository>(
    (ref) => OnboardingRepository(ref.watch(apiClientProvider)));

/// UI-22 rule 5: the first word of `displayName`; null when there is no name.
String? firstNameOf(String? displayName) {
  final parts = (displayName ?? '').trim().split(RegExp(r'\s+'));
  return parts.first.isEmpty ? null : parts.first;
}
