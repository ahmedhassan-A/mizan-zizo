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
    expect(n, lessThan(160), reason: 'baseline at this commit; lower it as translation proceeds');
  });
}
