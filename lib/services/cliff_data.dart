import 'dart:convert';

import '../core/level_label.dart';
import 'script_sync.dart';

/// 절벽구간 자료(사용자 12-03 확정) — `assets/data/cliff/levels_ru.json`·`words_ru.json`(tools/cliff_json_ru.py).
/// 서버 원고(ScriptSync)로도 받아 새 빌드 없이 고친다. 받은 것이 없으면 앱 안 파일을 읽는다.
class CliffBands {
  /// L0 끝, L1 끝, L2 끝, L3 끝, L4 끝(= 학습 범위 끝).
  final List<int> ends;
  const CliffBands(this.ends);

  /// 확정 값(사람 이름 뺀 12-03 재계산) — 원고를 못 읽을 때와 동기로 그려야 하는 메뉴 부제에만 쓴다.
  /// test/cliff_data_test.dart 가 levels_ru.json 과 같은지 검사한다.
  static const fallback = CliffBands([86, 460, 1195, 1423, 1706]);

  /// 단계 i(0 = L0) 의 내부 키. 옛 키를 그대로 쓴다: L0 = R1(옛 L0A·L0B 를 합침), L1~L3 = R3~R5, L4 = R6.
  static const keys = ['R1', 'R3', 'R4', 'R5', 'R6'];

  int get cap => ends.last;

  /// 학습 범위 끝을 천 단위 쉼표로(「1,706」).
  String get capLabel => cap.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');

  /// 순위 → 내부 키(L0 = R1, L1 = R3 …), 학습 범위 밖은 X.
  String regionOf(int rank) {
    for (var i = 0; i < ends.length; i++) {
      if (rank <= ends[i]) return keys[i];
    }
    return kCliffOut;
  }

  /// 내부 키의 순위 범위(처음, 끝). X 는 끝이 없다(-1). 옛 R2(L0B) 키는 L0 으로 읽는다.
  (int, int) rangeOf(String region) {
    if (region == kCliffOut) return (cap + 1, -1);
    final i = keys.indexOf(region == 'R2' ? 'R1' : region);
    return (i == 0 ? 1 : ends[i - 1] + 1, ends[i]);
  }

  static CliffBands fromLevels(Map<String, dynamic> d) =>
      CliffBands([for (final l in (d['levels'] as List).cast<Map<String, dynamic>>()) l['to'] as int]);
}

/// 학습 범위 밖 낱말의 내부 키(지우지 않고 목록 끝에 둔다).
const kCliffOut = 'X';

class CliffWord {
  final int rank;
  final String word, reading, ko;

  /// 강세 부호(U+0301)를 붙인 꼴. 한 음절이거나 ё 로 쓰는 낱말은 빈 글자.
  final String stressed;

  /// 가르치지 않는 까닭(학습범위 밖). 없으면 학습 낱말.
  final String? x;
  const CliffWord(this.rank, this.word, this.reading, this.ko, this.x, {this.stressed = ''});
}

class CliffData {
  CliffData._();

  static Future<Map<String, dynamic>> levels() async =>
      jsonDecode(await ScriptSync.instance.load('cliff/levels_ru.json')) as Map<String, dynamic>;

  static Future<CliffBands> bands() async {
    try {
      return CliffBands.fromLevels(await levels());
    } catch (_) {
      return CliffBands.fallback;
    }
  }

  /// 12+ 심사 기준으로 화면에서 숨기는 낱말(uk 12-08 공통 판정 10: 취함·클럽·비속어 뜻풀이) — 순위는 그대로 두고 목록에서만 뺀다.
  /// 'ана' 는 낱말이 아니라 사람 이름이라 뺀다(12-26).
  /// 거친 말·글자 토막은 낱말 자료(words_ru.json)에서 이미 뺐다(tools/data/word_fix_ru.json, 사용자 12-26) — 여기 적은 것은 빈도표(csv)로 세는 낱말 수에서도 빼려는 것.
  static const hidden = {
    'пьяный', 'клуб', 'ана', //
    'сука', 'дурак', 'дура', 'сволочь', 'гад', 'чёртовый', 'подлец', 'мерзавец', 'негодяй', 'идиот', 'болван', 'девка', 'башка', 'побрать',
  };

  static Future<List<CliffWord>> words() async {
    final j = jsonDecode(await ScriptSync.instance.load('cliff/words_ru.json')) as Map<String, dynamic>;
    return [
      for (final w in (j['words'] as List).cast<Map<String, dynamic>>())
        if (!hidden.contains(w['word']))
        CliffWord(w['rank'] as int, w['word'] as String, w['reading'] as String? ?? '', w['ko'] as String? ?? '', w['x'] as String?,
            stressed: w['stressed'] as String? ?? ''),
    ];
  }

  /// 구간 이름표 — L0~L4, 학습 범위 밖은 그 이름.
  static String label(String region) => region == kCliffOut ? '학습범위 밖' : cliffLabel(region);
}
