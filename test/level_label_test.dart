import 'package:flutter_test/flutter_test.dart';
import 'package:russian_universe/core/level_label.dart';

void main() {
  test('화면 표기: 절벽 R1~R5 → L0~L4, 회화 R0~R5 → L0~L5, 언어감각 L1~L10 → S1~S10', () {
    expect(cliffLabel('R1'), 'L0');
    expect(cliffLabel('R5'), 'L4');
    expect(cliffLabel('C'), 'C');
    expect(dialogueLabel('R0'), 'L0');
    expect(dialogueLabel('R5'), 'L5');
    expect(dialogueLabel('3'), '3');
    expect(senseLabel('L1'), 'S1');
    expect(senseLabel('L10'), 'S10');
  });
}
