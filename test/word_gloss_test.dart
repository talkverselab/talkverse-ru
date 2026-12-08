import 'package:flutter_test/flutter_test.dart';
import 'package:russian_universe/core/ui_lang.dart';

/// 낱말 뜻이 화면 문구 번역에 덮이지 않는다 — 「끝」은 단추로는 Done, 낱말로는 end.
void main() {
  test('낱말 전용 뜻이 화면 문구보다 먼저', () {
    UiLang.debugUseLayers('en', [
      {'s': {'끝': 'Done', '다음': 'Next'}},
      {'s': {'고양이': 'cat'}, 'c': {'끝': 'end'}},
    ]);
    expect(UiLang.tr('끝'), 'Done');
    expect(UiLang.trWord('끝'), 'end');
    expect(UiLang.trWord('고양이'), 'cat');
    expect(UiLang.trWord('다음'), 'Next');
  });
}
