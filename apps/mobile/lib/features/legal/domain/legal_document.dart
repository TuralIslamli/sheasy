enum LegalDoc { terms, privacy }

enum LegalBlockKind { heading, paragraph, bullet }

typedef LegalBlock = ({LegalBlockKind kind, String text});

/// A bundled legal text in the FB-02 rule 2 format.
class LegalDocument {
  const LegalDocument(
      {required this.version, required this.draft, required this.blocks});

  final String version;
  final bool draft;
  final List<LegalBlock> blocks;

  /// `assets/legal/{doc}_{lang}.txt`; any language but ru/en → az (rule 3).
  static String asset(LegalDoc doc, String languageCode) {
    final lang = const {'ru', 'en'}.contains(languageCode) ? languageCode : 'az';
    return 'assets/legal/${doc.name}_$lang.txt';
  }

  factory LegalDocument.parse(String source) {
    var version = '';
    var draft = false;
    var header = true;
    final blocks = <LegalBlock>[];
    for (final line in source.split(RegExp(r'\r?\n'))) {
      if (header && line.startsWith('@')) {
        final i = line.indexOf(' ');
        final key = i < 0 ? line : line.substring(0, i);
        final value = i < 0 ? '' : line.substring(i + 1).trim();
        if (key == '@version') version = value;
        if (key == '@status' && value == 'draft') draft = true;
        continue;
      }
      header = false;
      if (line.trim().isEmpty) continue;
      blocks.add(line.startsWith('## ')
          ? (kind: LegalBlockKind.heading, text: line.substring(3))
          : line.startsWith('- ')
              ? (kind: LegalBlockKind.bullet, text: line.substring(2))
              : (kind: LegalBlockKind.paragraph, text: line));
    }
    return LegalDocument(version: version, draft: draft, blocks: blocks);
  }
}
