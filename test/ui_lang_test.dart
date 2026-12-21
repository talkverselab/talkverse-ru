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
  test('뜻풀이 묶음: 고른 언어 것이 없으면 영어 것을 쓴다', () {
    expect(UiLang.contentOrder('ko'), isEmpty);
    expect(UiLang.contentOrder('en'), ['en']);
    expect(UiLang.contentOrder('th'), ['en', 'th']);
    // 화면 문구(th) + 영어 뜻풀이만 있을 때
    UiLang.debugUseLayers('th', [
      {'s': {'저장': 'บันทึก'}},
      {'s': {'역이 어디예요?': 'Where is the station?'}},
    ]);
    expect(tr('저장'), 'บันทึก');
    expect(tr('역이 어디예요?'), 'Where is the station?');
    // 고른 언어 뜻풀이가 오면 그것이 이긴다
    UiLang.debugUseLayers('th', [
      {'s': {'역이 어디예요?': 'Where is the station?'}},
      {'s': {'역이 어디예요?': 'สถานีอยู่ที่ไหน'}},
    ]);
    expect(tr('역이 어디예요?'), 'สถานีอยู่ที่ไหน');
  });
  test('29개 언어, 한국어가 처음, 가르치는 러시아어는 없음', () {
    expect(UiLang.langs.length, 29);
    expect(UiLang.langs.first.$1, 'ko');
    expect(UiLang.langs.map((l) => l.$1), contains('vi'));
    expect(UiLang.langs.map((l) => l.$1), isNot(contains('ru')));
    // 12-13 추가 7개는 기존 언어 뒤에 이 차례로
    expect(UiLang.langs.skip(22).map((l) => l.$1).toList(), ['zh-Hans', 'tr', 'pl', 'hu', 'el', 'ar', 'fa']);
    expect(UiLang.langs.map((l) => l.$1).toSet().length, 29);
  });
  test('아랍어·페르시아어만 오른쪽에서 왼쪽', () {
    expect([for (final l in UiLang.langs) if (UiLang.isRtl(l.$1)) l.$1], ['ar', 'fa']);
    UiLang.debugUse('ar', const {});
    expect(UiLang.rtl, isTrue);
    expect(UiLang.arrowFwd, '←');
    UiLang.debugUse('zh-Hans', const {});
    expect(UiLang.rtl, isFalse);
    expect(UiLang.arrowFwd, '→');
  });
}
