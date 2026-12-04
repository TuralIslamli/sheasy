import 'package:flutter_riverpod/flutter_riverpod.dart';

class RegistrationState {
  final List<String> sectors;

  const RegistrationState({this.sectors = const []});

  RegistrationState copyWith({List<String>? sectors}) =>
      RegistrationState(sectors: sectors ?? this.sectors);
}

class RegistrationNotifier extends StateNotifier<RegistrationState> {
  RegistrationNotifier() : super(const RegistrationState());

  void toggleSector(String sector) {
    final current = List<String>.from(state.sectors);
    if (current.contains(sector)) {
      current.remove(sector);
    } else {
      current.add(sector);
    }
    state = state.copyWith(sectors: current);
  }
}

final registrationProvider =
    StateNotifierProvider<RegistrationNotifier, RegistrationState>(
  (ref) => RegistrationNotifier(),
);
