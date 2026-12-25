import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:russian_universe/services/art_service.dart';
import 'package:russian_universe/services/cliff_data.dart';
import 'package:russian_universe/services/episode_words.dart';

/// 낱말 그림은 낱말이 정확히 맞을 때만(12-26) — 순위 번호가 같은 다른 낱말의 그림을 가져오지 않는다.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('그림이 없는 낱말에는 순위가 같아도 남의 그림이 붙지 않는다', () async {
    ArtService.instance.setForTest(json.encode({
      'base': 'https://x/art',
      'items': [{'rank': 203, 'word': 'глаз', 'key_512': 'ru/512/eye.webp'}],
    }));
    expect((await EpisodeWords.art(const CliffWord(203, 'казаться', '', '', null))).url, isNull);
    expect((await EpisodeWords.art(const CliffWord(999, 'глаз', '', '', null))).url, 'https://x/art/ru/512/eye.webp');
    expect(ArtService.instance.urlForSync('казаться'), isNull);
  });

  test('학습 낱말에 사람 이름(이름·부칭·성)이 없다', () async {
    const names = {'саша', 'петя', 'ваня', 'маша', 'катя', 'иван', 'анна', 'сергей', 'николай', 'коля', 'наташа', 'миша', 'иванович', 'петрович', 'ленин', 'сталин'};
    final words = await CliffData.words();
    expect(words.length, greaterThan(2000));
    expect(words.where((w) => names.contains(w.word) || RegExp(r'^\((이름|부칭|성)\)[^;]*$').hasMatch(w.ko)).map((w) => w.word), isEmpty);
  });
}
