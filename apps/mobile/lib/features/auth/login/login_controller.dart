import 'package:flutter_riverpod/flutter_riverpod.dart';

class LoginState {
  final String phone;
  final String password;

  const LoginState({this.phone = '', this.password = ''});

  LoginState copyWith({String? phone, String? password}) => LoginState(
        phone: phone ?? this.phone,
        password: password ?? this.password,
      );
}

class LoginNotifier extends StateNotifier<LoginState> {
  LoginNotifier() : super(const LoginState());

  void setPhone(String phone) => state = state.copyWith(phone: phone);
  void setPassword(String password) => state = state.copyWith(password: password);
}

final loginProvider = StateNotifierProvider<LoginNotifier, LoginState>(
  (ref) => LoginNotifier(),
);
