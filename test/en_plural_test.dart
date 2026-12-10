import 'package:flutter_test/flutter_test.dart';
import 'package:russian_universe/core/l10n.dart';

void main() {
  test('영어 단수: 1 episode, 21 episodes 는 그대로', () {
    UiLang.debugUseLayers('en', [
      {'s': {}, 't': [['{0}편 · 통과 {1}', '{0} episodes · {1} passed']]},
    ]);
    expect(trf('{0}편 · 통과 {1}', [1, 0]), '1 episode · 0 passed');
    expect(trf('{0}편 · 통과 {1}', [21, 1]), '21 episodes · 1 passed');
    expect(trf('{0}편 · 통과 {1}', [11, 0]), '11 episodes · 0 passed');
  });
}
