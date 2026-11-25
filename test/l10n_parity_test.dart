import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  Map<String, dynamic> load(String l) => json.decode(File('lib/l10n/app_$l.arb').readAsStringSync()) as Map<String, dynamic>;

  test('ar and en ARB files have exactly the same keys and placeholders', () {
    final ar = load('ar'), en = load('en');
    final ak = ar.keys.where((k) => !k.startsWith('@@')).toSet();
    final ek = en.keys.where((k) => !k.startsWith('@@')).toSet();
    expect(ak.difference(ek), isEmpty, reason: 'keys missing in en');
    expect(ek.difference(ak), isEmpty, reason: 'keys missing in ar');
    for (final k in ak.where((k) => !k.startsWith('@'))) {
      final ph = RegExp(r'\{(\w+)\}');
      Set<String> names(Map<String, dynamic> m) => ph.allMatches('${m[k]}').map((x) => x.group(1)!).toSet();
      expect(names(en), names(ar), reason: 'placeholder mismatch in $k');
      expect('${en[k]}'.trim().isNotEmpty, isTrue, reason: 'empty en for $k');
    }
  });

  test('English strings carry no Arabic letters (except deliberate Arabic-name labels)', () {
    final en = load('en');
    final bad = <String>[];
    for (final e in en.entries.where((e) => !e.key.startsWith('@'))) {
      if (RegExp(r'[\u0600-\u06FF]').hasMatch('${e.value}')) bad.add(e.key);
    }
    // اسم اللغة العربية يُعرض بالعربية عمدًا في قائمة اللغات.
    expect(bad.where((k) => !k.toLowerCase().contains('lang') && k != 'numArabic'), isEmpty);
  });

  test('untranslated Arabic literal count is reported and can only go down', () {
    var n = 0;
    final exempt = <String>[];
    final marker = RegExp(r'l10n-ok: \S'); // documented exemption: marker + reason on the same line
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart') && !f.path.contains('l10n'))) {
      for (final l in f.readAsLinesSync()) {
        if (RegExp(r"'[^'\n]*[\u0600-\u06FF][^'\n]*'").hasMatch(l) && !l.contains('tr(') && !l.contains('context.t')) {
          // Legitimate Arabic (locale DATA like digits/separators, canonical Arabic legal
          // originals with an English twin, the Arabic half of a display branch) stays, but only
          // with a documented marker; accuracy over counter reduction.
          if (marker.hasMatch(l)) {
            exempt.add('${f.path}: ${l.trim()}');
            continue;
          }
          n++;
        }
      }
    }
    // ignore: avoid_print
    print('REMAINING_ARABIC_LITERAL_LINES=$n');
    // ignore: avoid_print
    print('EXEMPTED_DOCUMENTED_LINES=${exempt.length}');
    // Reviewable control (reviewer 122): an exemption only counts when its file's exempted-line
    // count matches this reviewed manifest, so adding a marker silently fails the test. Update
    // the manifest in the same reviewed change that adds or removes an exemption.
    const manifest = <String, int>{
      'lib/src/app.dart': 1,
      'lib/src/core/assets/catalog.dart': 16,
      'lib/src/core/format/numfmt.dart': 18,
      'lib/src/core/money/money.dart': 2,
      'lib/src/data/lock_state.dart': 2,
      'lib/src/data/portfolio_db.dart': 2,
      'lib/src/data/push_display.dart': 4,
      'lib/src/data/sync_engine.dart': 1,
      'lib/src/data/sync_providers.dart': 5,
      'lib/src/features/converter/converter_screen.dart': 1,
      'lib/src/features/intro/launch_intro.dart': 1,
      'lib/src/features/legal/legal_screen.dart': 2,
      'lib/src/features/more/account_panel.dart': 1,
      'lib/src/features/more/backup_panel.dart': 6,
      'lib/src/features/more/sync_conflicts_screen.dart': 28,
      'lib/src/features/prices/history_chart.dart': 2,
      'lib/src/features/wallet/weekly_summary_card.dart': 2,
      'lib/src/features/zakat/zakat_pdf.dart': 8,
      'lib/src/features/zakat/zakat_pdf_sheet.dart': 1,
    };
    final perFile = <String, int>{};
    for (final e in exempt) {
      final path = e.substring(0, e.indexOf(':'));
      perFile[path] = (perFile[path] ?? 0) + 1;
    }
    expect(perFile, manifest, reason: 'exemption manifest drift: a marker was added or removed without review');
    // Ratchet bound to the actual remaining baseline (reviewer 122): lower it as translation
    // proceeds; any increase fails.
    expect(n, lessThanOrEqualTo(0), reason: 'baseline at this commit; lower it as translation proceeds');
  });
}
