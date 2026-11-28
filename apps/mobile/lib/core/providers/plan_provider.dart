import 'package:flutter_riverpod/flutter_riverpod.dart';

final isProProvider =
    StateNotifierProvider<PlanNotifier, bool>((ref) => PlanNotifier());

class PlanNotifier extends StateNotifier<bool> {
  PlanNotifier() : super(false);

  void toggle() => state = !state;
  void set(bool value) => state = value;
}
