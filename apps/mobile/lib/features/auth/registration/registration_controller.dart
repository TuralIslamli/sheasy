import 'package:flutter_riverpod/flutter_riverpod.dart';

class RegistrationState {
  final String phone;
  final String otp;
  final String password;
  final List<String> sectors;

  const RegistrationState({
    this.phone = '',
    this.otp = '',
    this.password = '',
    this.sectors = const [],
  });

  RegistrationState copyWith({
    String? phone,
    String? otp,
    String? password,
    List<String>? sectors,
  }) =>
      RegistrationState(
        phone: phone ?? this.phone,
        otp: otp ?? this.otp,
        password: password ?? this.password,
        sectors: sectors ?? this.sectors,
      );
}

class RegistrationNotifier extends StateNotifier<RegistrationState> {
  RegistrationNotifier() : super(const RegistrationState());

  void setPhone(String phone) => state = state.copyWith(phone: phone);
  void setOtp(String otp) => state = state.copyWith(otp: otp);
  void setPassword(String password) => state = state.copyWith(password: password);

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
