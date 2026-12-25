import 'speaker_names_data.dart';
import 'ui_lang.dart';

/// 회화 화자 이름표 — 러시아어 이름을 화면 언어에서 읽히는 글자로(NOTICES 12-09 「말한 사람 꼬리표」, uk 12-25).
/// 키릴 문자를 읽는 화면(kk·mn)은 러시아어 그대로(강세 부호만 뺌). 표에 없는 이름은 로마자로 바꿔 보인다.
class SpeakerNames {
  SpeakerNames._();

  static const _cyrillicUi = {'kk', 'mn'};

  static String _plain(String s) => s.replaceAll('\u0301', '');

  /// 화면 언어 [code] 로 보일 이름표.
  static String label(String raw, [String? code]) {
    final c = code ?? UiLang.code;
    final key = _plain(raw).trim();
    if (_cyrillicUi.contains(c)) return key;
    final hit = kSpeakerNames[key]?[c];
    if (hit != null && hit.isNotEmpty) return hit;
    return latin(key);
  }

  /// 'm'·'f'·null — 이름으로 아는 성별(편 파일 genders 가 없을 때 목소리 고르기).
  static String? gender(String raw) {
    final g = kSpeakerGender[_plain(raw).trim()];
    return g == null ? null : (g == 'f' ? 'female' : 'male');
  }

  static const _map = {
    'а': 'a', 'б': 'b', 'в': 'v', 'г': 'g', 'д': 'd', 'е': 'e', 'ё': 'yo', 'ж': 'zh', 'з': 'z', 'и': 'i', 'й': 'y',
    'к': 'k', 'л': 'l', 'м': 'm', 'н': 'n', 'о': 'o', 'п': 'p', 'р': 'r', 'с': 's', 'т': 't', 'у': 'u', 'ф': 'f',
    'х': 'kh', 'ц': 'ts', 'ч': 'ch', 'ш': 'sh', 'щ': 'shch', 'ъ': '', 'ы': 'y', 'ь': '', 'э': 'e', 'ю': 'yu', 'я': 'ya',
  };

  /// 키릴 → 로마자(표에 없는 이름의 대비책).
  static String latin(String s) {
    final b = StringBuffer();
    for (final ch in s.split('')) {
      final low = ch.toLowerCase();
      final t = _map[low];
      if (t == null) {
        b.write(ch);
      } else if (ch != low && t.isNotEmpty) {
        b.write(t[0].toUpperCase() + t.substring(1));
      } else {
        b.write(t);
      }
    }
    return b.toString();
  }
}
