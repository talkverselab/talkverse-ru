import 'package:flutter_test/flutter_test.dart';
import 'package:russian_universe/services/speak_match.dart';

// 외부 리뷰 12-13: 강세 부호·ё 때문에 옳게 말해도(옳게 쳐도) 틀린 것으로 나오던 것
void main() {
  test('강세 부호를 지우고 ё 를 е 로 맞춘다', () {
    expect(SpeakMatch.words('Приве́т!'), ['привет']);
    expect(SpeakMatch.words('Всё хорошо́'), ['все', 'хорошо']);
    expect(SpeakMatch.pass('Приве́т, как дела́?', 'привет как дела'), isTrue);
    expect(SpeakMatch.pass('Ещё раз', 'еще раз'), isTrue);
  });
}
