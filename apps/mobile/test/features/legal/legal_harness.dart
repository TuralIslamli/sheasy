import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:sheasy/features/legal/domain/legal_document.dart';

/// Serves one fixed text for every asset key and records the keys.
class StringBundle extends CachingAssetBundle {
  StringBundle(this.text);

  final String text;
  final keys = <String>[];

  @override
  Future<ByteData> load(String key) async {
    keys.add(key);
    return ByteData.sublistView(utf8.encode(text));
  }
}

const shortDoc = '@version 2026-12-01\n@status draft\n## 1. Başlıq\n'
    'Abzas mətni.\n- Birinci bənd';

/// The bundled file, parsed (test reads it from disk, the app from rootBundle).
LegalDocument bundled(LegalDoc doc, String lang) => LegalDocument.parse(
    File(LegalDocument.asset(doc, lang)).readAsStringSync());

String firstHeading(LegalDocument d) =>
    d.blocks.firstWhere((b) => b.kind == LegalBlockKind.heading).text;

String lastHeading(LegalDocument d) =>
    d.blocks.lastWhere((b) => b.kind == LegalBlockKind.heading).text;
