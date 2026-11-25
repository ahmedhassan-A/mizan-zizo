import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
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
    // Reviewable control (reviewer 122; strengthened to content hashes, reviewer F.3): each file's
    // exempted lines are pinned by a CONTENT HASH (sha256-16 of the sorted trimmed lines), not just a
    // count, so swapping an exempted line's content also fails. Update the hash in the same reviewed
    // change that adds, removes or edits an exemption.
    const manifest = <String, String>{
      'lib/src/app.dart': '0c480ddb050ca7ad',
      'lib/src/core/assets/catalog.dart': '6bbecdba2a2b26ae',
      'lib/src/core/format/numfmt.dart': '22552f2ff323ee3e',
      'lib/src/core/money/money.dart': '7ef69c0d5770e139',
      'lib/src/data/lock_state.dart': '1d19aca559a3bcce',
      'lib/src/data/portfolio_db.dart': '58cb7d0d9ea3a349',
      'lib/src/data/push_display.dart': '5c4b229f01d432d5',
      'lib/src/data/sync_engine.dart': 'bc631c9e6a78f28a',
      'lib/src/data/sync_providers.dart': 'c974e76cbbdbab7a',
      'lib/src/features/converter/converter_screen.dart': '63d7396752fa35eb',
      'lib/src/features/intro/launch_intro.dart': '776c4730d8cddaad',
      'lib/src/features/legal/legal_screen.dart': '4518f51c0e0555a1',
      'lib/src/features/more/account_panel.dart': '480176ffe694e755',
      'lib/src/features/more/backup_panel.dart': 'cdb9e2073779b544',
      'lib/src/features/more/sync_conflicts_screen.dart': '9b58330975c79450',
      'lib/src/features/prices/history_chart.dart': '4053e60ba255e0bc',
      'lib/src/features/wallet/weekly_summary_card.dart': 'be15314e029f130b',
      'lib/src/features/zakat/zakat_pdf.dart': 'e8ea8275598b2e86',
    };
    final perFile = <String, List<String>>{};
    for (final e in exempt) {
      final path = e.substring(0, e.indexOf(':'));
      perFile.putIfAbsent(path, () => []).add(e.substring(e.indexOf(':') + 2));
    }
    String digest(List<String> lines) =>
        sha256.convert(utf8.encode((lines..sort()).join('\n'))).toString().substring(0, 16);
    final actual = {for (final e in perFile.entries) e.key: digest(e.value)};
    final counts = {for (final e in perFile.entries) e.key: e.value.length};
    expect(actual, manifest, reason: 'exemption content drift (counts: $counts): a marker or exempted line was added, removed or edited without review');
    // Ratchet bound to the actual remaining baseline (reviewer 122): lower it as translation
    // proceeds; any increase fails.
    expect(n, lessThanOrEqualTo(0), reason: 'baseline at this commit; lower it as translation proceeds');
  });
}
