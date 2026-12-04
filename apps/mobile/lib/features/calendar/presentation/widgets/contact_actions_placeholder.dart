import 'package:flutter/material.dart';

/// Placeholder slot for the quick actions «Zəng et» / «Mesaj» built in UI-32.
/// UI-25 only reserves the layout position; UI-32 replaces this widget with
/// the real `ContactActions`. Rendered only when the client has a phone.
///
/// It takes zero space so it does not disturb current layouts, and tapping it
/// does nothing (the card tap that opens the detail is handled by the parent).
class ContactActionsPlaceholder extends StatelessWidget {
  final String phone;
  final String appointmentId;

  const ContactActionsPlaceholder({
    super.key,
    required this.phone,
    required this.appointmentId,
  });

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
