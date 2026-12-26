import 'package:flutter/foundation.dart';
import '../core/prefs.dart';

/// 외우기 모드: 전체 보기 / 러시아어·독음 가림 / 뜻 가림.
enum StudyMode { all, hideTx, hideKo }

/// 외운 단어·문장 저장소 (원문 키, Prefs 영구 저장).
class MemorizedStore {
  MemorizedStore._();
  static const _key = 'memorized_words';

  /// 철자를 바로잡은 낱말(옛 글자 → 새 글자, 12-26) — 글자가 열쇠라, 외운 표시·틀린 낱말 표시가 떨어지지 않게 읽을 때 새 글자로 잇는다.
  /// 원본 = tools/data/word_fix_ru.json 의 rename(шофер 는 빈도표에서 고침).
  static const renamed = {
    'ладный': 'ладно', 'деньга': 'деньги', 'счастие': 'счастье', 'родный': 'родной', 'честной': 'честный', //
    'прочить': 'прочий', 'че': 'чё', 'несчастие': 'несчастье', 'воскресение': 'воскресенье', 'шофер': 'шофёр', 'угодный': 'угодно',
  };
  static Set<String> carry(Iterable<String>? saved) => {for (final k in saved ?? const <String>[]) renamed[k] ?? k};
  static final Set<String> _set = {};
  static final ValueNotifier<int> version = ValueNotifier(0);
  static bool _loaded = false;

  static Future<void> load() async {
    if (_loaded) return;
    final p = await Prefs.getInstance();
    _set.addAll(carry(p.getStringList(_key)));
    _loaded = true;
    version.value++;
  }

  static bool contains(String key) => _set.contains(key);

  static Future<void> toggle(String key) async {
    if (!_set.remove(key)) _set.add(key);
    version.value++;
    final p = await Prefs.getInstance();
    await p.setStringList(_key, _set.toList());
  }
}
