import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sheasy/core/api/api_models.dart' show ClientRef;
import 'package:sheasy/features/onboarding/domain/profile_format.dart';

/// Whose number is in a phone field, asked before the save (TECH-75 rules
/// 13–14, 19–21). The answer lives here only: never on disk or in a log.
class PhoneCheck {
  PhoneCheck(this._find, {required this.onTaken});

  final Future<ClientRef?> Function(String digits) _find;
  final VoidCallback onTaken;

  String _digits = '';
  Timer? _pause;
  Future<void>? _request;

  /// The client who has the number, once found.
  ClientRef? get takenBy => _takenBy;
  ClientRef? _takenBy;

  /// The number in the field: looked up in 300 ms if it is a full one, at once
  /// when the app put it there ([now]), not at all when it is [known] free.
  void update(String digits, {bool now = false, bool known = false}) {
    if (digits == _digits) return;
    _digits = digits;
    _takenBy = null;
    _request = null;
    _pause?.cancel();
    _pause = null;
    if (known || !isPhoneComplete(digits)) return;
    if (now) {
      _ask();
    } else {
      _pause = Timer(const Duration(milliseconds: 300), _ask);
    }
  }

  /// Ends when the current number is checked; a waiting check starts at once.
  /// A failed check leaves [takenBy] null: it does not stop the save.
  Future<void> done() {
    if (_pause?.isActive ?? false) _ask();
    return _request ?? Future.value();
  }

  void _ask() {
    _pause?.cancel();
    final digits = _digits;
    _request = () async {
      ClientRef? found;
      try {
        found = await _find(digits);
      } catch (_) {
        return; // rule 21
      }
      if (found == null || digits != _digits) return;
      _takenBy = found;
      onTaken();
    }();
  }

  void dispose() => update('');
}
