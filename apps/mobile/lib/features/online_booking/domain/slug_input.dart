import 'dart:math';

import 'package:flutter/services.dart';

/// The letters of the server (`TextFold`): Azerbaijani, then Russian.
const _letters = {
  'ə': 'e', 'ı': 'i', 'ö': 'o', 'ü': 'u', 'ş': 's', 'ç': 'c', 'ğ': 'g', //
  'а': 'a', 'б': 'b', 'в': 'v', 'г': 'g', 'д': 'd', 'е': 'e', 'ё': 'yo',
  'ж': 'zh', 'з': 'z', 'и': 'i', 'й': 'y', 'к': 'k', 'л': 'l', 'м': 'm',
  'н': 'n', 'о': 'o', 'п': 'p', 'р': 'r', 'с': 's', 'т': 't', 'у': 'u',
  'ф': 'f', 'х': 'kh', 'ц': 'ts', 'ч': 'ch', 'ш': 'sh', 'щ': 'shch',
  'ъ': '', 'ы': 'y', 'ь': '', 'э': 'e', 'ю': 'yu', 'я': 'ya',
};

/// Typed or pasted text → what the link field shows (TECH-135 item 11).
/// Only the start of a long paste: a link has 30 characters at most.
String foldSlugInput(String text) => text
    .substring(0, min(text.length, 200))
    .replaceAll('İ', 'i') // lower-casing İ adds a combining dot
    .toLowerCase()
    .split('')
    .map((c) => _letters[c] ?? c)
    .join()
    .replaceAll(RegExp(r'[^a-z0-9\-\s]'), '')
    .trimLeft()
    .replaceAll(RegExp(r'-*(?:\s+-*)+'), '-');

class SlugInputFormatter extends TextInputFormatter {
  const SlugInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final text = foldSlugInput(newValue.text);
    if (text == newValue.text) return newValue;
    // The cursor stays after what was typed: fold what is before it.
    final end = newValue.selection.extentOffset;
    final offset = end < 0
        ? text.length
        : foldSlugInput(newValue.text.substring(0, end))
            .length
            .clamp(0, text.length);
    return TextEditingValue(
        text: text, selection: TextSelection.collapsed(offset: offset));
  }
}
