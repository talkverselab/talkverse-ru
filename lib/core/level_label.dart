/// 화면에 보이는 단계 이름(VI_STANDARD §1·§2, 사용자 11-29 「Level 약자로 통일」). 내부 키(R1·r1_·dialogues/R1/·page id)는 그대로.
library;

/// 절벽 구간: 키 R1~R5 → 화면 L0A·L0B·L1·L2·L3(사용자 12-01).
const kCliffNames = ['L0A', 'L0B', 'L1', 'L2', 'L3'];
String cliffLabel(String region) =>
    RegExp(r'^R[1-5]$').hasMatch(region) ? kCliffNames[int.parse(region.substring(1)) - 1] : region;

/// 회화 단계: 키 R1~R4 → 화면 L1~L4. R0·R5 편은 L 번호 없이(빈 글자) 한국어 이름(왕초보·최상급)만 보인다 —
/// 회화는 L1~L4 네 단계까지(L0·L5 없음, 사용자 12-01). 두 단계의 편을 어느 단계로 옮길지는 사용자 확정 전.
String dialogueLabel(String level) => switch (level) {
      'R0' || 'R5' => '',
      _ => RegExp(r'^R[1-4]$').hasMatch(level) ? 'L${level.substring(1)}' : level,
    };

/// 언어감각 급: id L1~L10 → 화면 S1~S10(S = 세션).
String senseLabel(String id) => RegExp(r'^L\d+$').hasMatch(id) ? 'S${id.substring(1)}' : id;
