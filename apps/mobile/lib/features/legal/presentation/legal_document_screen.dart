import 'package:flutter/material.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/features/legal/domain/legal_document.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// FB-02: Terms of Use / Privacy Policy from the app bundle, offline.
class LegalDocumentScreen extends StatefulWidget {
  const LegalDocumentScreen({super.key, required this.doc});

  final LegalDoc doc;

  static Future<void> open(BuildContext context, LegalDoc doc) =>
      Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => LegalDocumentScreen(doc: doc)));

  @override
  State<LegalDocumentScreen> createState() => _LegalDocumentScreenState();
}

class _LegalDocumentScreenState extends State<LegalDocumentScreen> {
  Future<LegalDocument>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // cache: false — read once per screen; a cached Future would also outlive
    // the test zone that created it and never complete in the next test.
    _future ??= DefaultAssetBundle.of(context)
        .loadString(
            LegalDocument.asset(
                widget.doc, Localizations.localeOf(context).languageCode),
            cache: false)
        .then(LegalDocument.parse);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final body = AppTextStyles.bodyMd().copyWith(color: t.textPrimary);

    Widget block(LegalBlock b) => switch (b.kind) {
          LegalBlockKind.heading => Padding(
              padding: const EdgeInsets.only(top: AppSpace.s4, bottom: AppSpace.s2),
              child: Text(b.text,
                  style: AppTextStyles.titleSm().copyWith(color: t.textPrimary)),
            ),
          LegalBlockKind.paragraph => Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.s2),
              child: Text(b.text, style: body),
            ),
          LegalBlockKind.bullet => Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.s2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('•', style: body),
                  const SizedBox(width: AppSpace.s2),
                  Expanded(child: Text(b.text, style: body)),
                ],
              ),
            ),
        };

    return Scaffold(
      backgroundColor: t.bgScreen,
      appBar: AppBar(
        backgroundColor: t.bgScreen,
        elevation: 0,
        leading: BackButton(color: t.textPrimary),
        title: Text(
            widget.doc == LegalDoc.terms ? l.legal_terms : l.legal_privacy,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.titleSm().copyWith(color: t.textPrimary)),
      ),
      body: SafeArea(
        top: false,
        child: FutureBuilder<LegalDocument>(
          future: _future,
          builder: (context, snap) {
            final d = snap.data;
            if (d == null) return const Center(child: CircularProgressIndicator());
            return SelectionArea(
              child: ListView(
                padding: const EdgeInsets.all(AppSpace.s4),
                children: [
                  if (d.draft)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: AppSpace.s2),
                        padding: const EdgeInsets.symmetric(
                            horizontal: AppSpace.s3, vertical: AppSpace.s1),
                        decoration: BoxDecoration(
                          color: t.statusWarningSubtle,
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                        ),
                        child: Text(l.legal_draft,
                            style: AppTextStyles.pillBadge()
                                .copyWith(color: t.statusWarning)),
                      ),
                    ),
                  Text(l.legal_version(d.version.split('-').reversed.join('.')),
                      style: AppTextStyles.bodySm()
                          .copyWith(color: t.textSecondary)),
                  for (final b in d.blocks) block(b),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
