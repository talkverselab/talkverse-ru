/// 화면에 보이는 단계 이름(VI_STANDARD §1·§2, 사용자 11-29 「Level 약자로 통일」). 내부 키(R1·r1_·dialogues/R1/·page id)는 그대로.
library;

/// 절벽 구간: 키 R1~R5 → 화면 L0~L4(한 칸 내림).
String cliffLabel(String region) =>
    RegExp(r'^R[1-5]$').hasMatch(region) ? 'L${int.parse(region.substring(1)) - 1}' : region;

/// 회화 단계: 키 R0~R5 → 화면 L0~L5(번호 그대로).
String dialogueLabel(String level) => RegExp(r'^R[0-5]$').hasMatch(level) ? 'L${level.substring(1)}' : level;

/// 언어감각 급: id L1~L10 → 화면 S1~S10(S = 세션).
String senseLabel(String id) => RegExp(r'^L\d+$').hasMatch(id) ? 'S${id.substring(1)}' : id;
