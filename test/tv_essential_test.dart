import 'package:flutter_test/flutter_test.dart';
import 'package:russian_universe/services/dialogue_service.dart';

// 토크버스 필수 회화(12-14): 편 파일의 series 만 보고 맨 위 줄에 올린다 — 서버 원고에서 series 를 빼면 빌드 없이 내려간다.
void main() {
  Map<String, dynamic> ep(String id, {String? series}) => {
        'id': id,
        'region': 'R1',
        'island': 'life',
        'series': ?series,
        'turns': [
          {'num': 1, 'speaker': 'A', 'es': 'Да.', 'ko': '응.', 'rd': '다'}
        ],
      };

  test('series 가 있으면 필수, 빼면 일반 편', () {
    expect(Dialogue.fromJson(ep('tv_01', series: '토크버스 필수 회화')).essential, isTrue);
    expect(Dialogue.fromJson(ep('tv_01', series: '토크버스 필수 회화')).series, '토크버스 필수 회화');
    expect(Dialogue.fromJson(ep('tv_01')).essential, isFalse);
    expect(Dialogue.fromJson(ep('tv_01', series: '')).essential, isFalse);
  });
}
