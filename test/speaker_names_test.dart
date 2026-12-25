import 'package:flutter_test/flutter_test.dart';
import 'package:russian_universe/core/speaker_names.dart';
import 'package:russian_universe/services/dialogue_service.dart';

void main() {
  test('이름표: 화면 언어 글자로, 키릴을 읽는 화면은 그대로, 표에 없으면 로마자', () {
    expect(SpeakerNames.label('Ка́тя', 'ko'), '까쨔');
    expect(SpeakerNames.label('Ка́тя', 'en'), 'Katya');
    expect(SpeakerNames.label('Ка́тя', 'kk'), 'Катя');
    expect(SpeakerNames.label('Ни́на Петро́вна', 'ja'), contains('・'));
    expect(SpeakerNames.label('Фёдор', 'th'), 'Fyodor');
  });

  test('목소리 성별: 편 파일 genders → 이름 → 기본값', () {
    Dialogue d(Map<String, dynamic> extra) => Dialogue.fromJson({
          'id': 'x_01',
          'speakers': {'A': '{name}', 'B': 'Ди́ма', 'C': 'Гали́на'},
          'turns': [],
          ...extra,
        });
    expect(d({}).voiceGender('B'), 'male');
    expect(d({}).voiceGender('C'), 'female');
    expect(d({'genders': {'C': 'male'}}).voiceGender('C'), 'male');
  });
}
