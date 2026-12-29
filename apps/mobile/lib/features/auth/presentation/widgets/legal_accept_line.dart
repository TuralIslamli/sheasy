import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/features/legal/domain/legal_document.dart';
import 'package:sheasy/features/legal/presentation/legal_document_screen.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// «Davam etməklə İstifadə şərtləri və Məxfilik siyasəti ilə razılaşırsınız»
/// with two inline links to the in-app documents (A2 §3.5, FB-02).
class LegalAcceptLine extends StatefulWidget {
  const LegalAcceptLine({super.key});

  @override
  State<LegalAcceptLine> createState() => _LegalAcceptLineState();
}

class _LegalAcceptLineState extends State<LegalAcceptLine> {
  final _terms = TapGestureRecognizer();
  final _privacy = TapGestureRecognizer();

  @override
  void dispose() {
    _terms.dispose();
    _privacy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    _terms.onTap = () => LegalDocumentScreen.open(context, LegalDoc.terms);
    _privacy.onTap = () => LegalDocumentScreen.open(context, LegalDoc.privacy);

    // Placeholders are split out of the localized sentence, so word order
    // stays per language.
    const tm = '\u0001', pm = '\u0002';
    final link = AppTextStyles.bodySm().copyWith(
        color: t.textPrimary, decoration: TextDecoration.underline);
    final spans = <InlineSpan>[];
    for (final part in l.legal_accept(tm, pm).split(RegExp('(?=[$tm$pm])|(?<=[$tm$pm])'))) {
      if (part == tm) {
        spans.add(TextSpan(text: l.legal_terms, style: link, recognizer: _terms));
      } else if (part == pm) {
        spans.add(
            TextSpan(text: l.legal_privacy, style: link, recognizer: _privacy));
      } else if (part.isNotEmpty) {
        spans.add(TextSpan(text: part));
      }
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 36),
      child: Text.rich(
        TextSpan(
            style: AppTextStyles.bodySm().copyWith(color: t.textSecondary),
            children: spans),
        textAlign: TextAlign.center,
      ),
    );
  }
}
