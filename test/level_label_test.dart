import 'package:flutter_test/flutter_test.dart';
import 'package:russian_universe/core/level_label.dart';

void main() {
  test('화면 표기: 절벽 R1~R6 → L0·L0·L1~L4(옛 L0A·L0B 는 L0 하나), 회화 R1~R4 → L1~L4(R0·R5 는 번호 없음), 언어감각 L1~L10 → S1~S10', () {
    expect([for (var i = 1; i <= 6; i++) cliffLabel('R$i')], ['L0', 'L0', 'L1', 'L2', 'L3', 'L4']);
    expect(cliffLabel('C'), 'C');
    expect([for (var i = 0; i <= 5; i++) dialogueLabel('R$i')], ['', 'L1', 'L2', 'L3', 'L4', '']);
    expect(dialogueLabel('3'), '3');
    expect(senseLabel('L1'), 'S1');
    expect(senseLabel('L10'), 'S10');
  });
}
