/// 한국어 장면 설명의 학습자 자리(「A」·`{name}`)를 이름으로 바꾸고, 바로 뒤 조사를 이름 받침에 맞춘다(2026-12-08).
/// 「A 가」→「내가」·「민수가」·「지현이」, 「{name}을」→「나를」, 「A 대신」→「나 대신」(조사가 아니면 띄어쓰기 그대로).
/// 이 파일의 한글은 화면 문구가 아니다 — `tools/i18n/extract_ui.py` SKIP_FILES.
String fillKoName(String scene, String n) {
  if (n.isEmpty) return scene;
  final last = n.codeUnitAt(n.length - 1);
  final batchim = last >= 0xAC00 && last <= 0xD7A3 && (last - 0xAC00) % 28 != 0;
  const pair = {'을': '를', '를': '를', '은': '는', '는': '는', '이': '가', '가': '가', '과': '와', '와': '와'};
  const back = {'를': '을', '는': '은', '가': '이', '와': '과'};
  const who = r'(?:\{name\}|(?<![A-Za-z])A(?![A-Za-z])(?= ?[가-힣]))';
  return scene.replaceAllMapped(
      RegExp('$who(?: ?(을|를|은|는|이|가|과|와)(?![가-힣])| (?=(?:에게|한테|에서|에|의|도|만|랑|보다|처럼)(?![가-힣])))?'), (m) {
    final j = m.group(1);
    if (j == null) return n;
    final v = pair[j]!;
    if (n == '나' && v == '가') return '내가';
    return n + (batchim ? back[v]! : v);
  });
}
