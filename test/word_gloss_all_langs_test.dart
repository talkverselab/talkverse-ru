import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:russian_universe/core/ui_lang.dart';

/// 낱말 화면에 나올 글자 = 번역 원고의 낱말 뜻(21개 화면 언어 전부).
/// 화면 문구 번역이 먼저 나오거나(회사 → Office), 옮긴 글자를 다시 찾아 다른 뜻이 되거나, 영어가 새는 것을 막는다.
/// 서버에 올릴 묶음(build/i18n_content, tools/i18n/pack_content.py 가 만든다)이 없으면 건너뛴다.
Map<String, dynamic> _json(String p) => json.decode(File(p).readAsStringSync()) as Map<String, dynamic>;

void main() {
  tearDown(() => UiLang.debugUse('ko', const {}));
  final dir = Directory('build/i18n_content');

  test('모든 화면 언어의 낱말 뜻이 원고와 같다', () {
    final kos = <String>{
      for (final w in (_json('assets/data/cliff/words_ru.json')['words'] as List)) if (w['x'] == null) w['ko'] as String? ?? '',
      for (final t in (_json('assets/data/opi/words_ru.json')['topics'] as List))
        for (final w in (t['words'] as List)) w['ko'] as String,
    }..removeWhere((k) => !k.contains(RegExp('[가-힣]')));
    final en = _json('${dir.path}/en.json');
    final bad = <String>[];
    var langs = 0;
    for (final f in Directory('data/i18n/content_tr').listSync().whereType<Directory>()) {
      final code = f.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
      final want = <String, Set<String>>{};
      for (final j in f.listSync().whereType<File>().where((x) => x.path.endsWith('.json'))) {
        _json(j.path).forEach((k, v) => (want[k] ??= {}).add('$v'));
      }
      final word = File('data/i18n/content_word/$code.json');
      if (word.existsSync()) _json(word.path).forEach((k, v) => want[k] = {'$v'});
      // 낱말 전용 번역이 없는 낱말(집·물 …)만 화면 문구 번역을 쓴다
      (_json('data/i18n/tr/$code.json')['s'] as Map<String, dynamic>).forEach((k, v) => want.putIfAbsent(k, () => {'$v'}));
      UiLang.debugUseLayers(code, [_json('assets/data/i18n/$code.json'), if (code != 'en') en, _json('${dir.path}/$code.json')]);
      langs++;
      for (final ko in kos) {
        final got = UiLang.trWord(ko);
        if (!(want[ko]?.contains(got) ?? false)) bad.add('$code $ko → $got (원고 ${want[ko]})');
        if (UiLang.trWord(got) != got || UiLang.tr(got) != got) bad.add('$code $ko: 두 번 찾으면 달라짐');
      }
    }
    expect(langs, 21);
    expect(bad, isEmpty);
  }, skip: dir.existsSync() ? false : '묶음 없음');
}
