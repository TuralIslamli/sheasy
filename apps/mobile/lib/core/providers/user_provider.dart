import 'package:flutter_riverpod/flutter_riverpod.dart';

class MockUser {
  final String firstName;
  final String lastName;
  final String phone;

  const MockUser({
    required this.firstName,
    required this.lastName,
    required this.phone,
  });

  String get displayName => '$firstName $lastName';
  String get initials => firstName.isNotEmpty ? firstName[0].toUpperCase() : '';
}

final userProvider = Provider<MockUser>((ref) {
  return const MockUser(
    firstName: 'Əli',
    lastName: 'M.',
    phone: '+994501234567',
  );
});
