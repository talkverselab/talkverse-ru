import 'package:flutter_test/flutter_test.dart';
import 'package:russian_universe/core/l10n.dart';
import 'package:russian_universe/core/ui_lang.dart';

void main() {
  tearDown(() => UiLang.debugUse('ko', const {}));

  test('한국어일 때는 그대로', () {
    expect(UiLang.tr('저장'), '저장');
    expect(tr('저장'), '저장');
    expect(trf('{0}개', [3]), '3개');
  });
  test('한글이 없으면 그대로', () {
    expect('Привет'.tr, 'Привет');
  });
  test('묶음의 문장·틀을 쓴다', () {
    UiLang.debugUse('en', {
      's': {'저장': 'Save'},
      't': [
        ['{0}/{1}회 마침', '{0}/{1} lessons done'],
      ],
    });
    expect(tr('저장'), 'Save');
    expect(trf('{0}/{1}회 마침', [2, 5]), '2/5 lessons done');
    expect(UiLang.tr('2/5회 마침'), '2/5 lessons done'); // 보간된 문장도 틀로 찾는다
    expect(tr('없는 문장'), '없는 문장');
  });
  test('22개 언어, 한국어가 처음', () {
    expect(UiLang.langs.length, 22);
    expect(UiLang.langs.first.$1, 'ko');
    expect(UiLang.langs.map((l) => l.$1), contains('vi'));
  });
}
