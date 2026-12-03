import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import '../core/tr_text.dart';
import '../core/prefs.dart';
import '../core/l10n.dart';
import '../core/theme.dart';

/// 한글독음(발음 표기) 표시/숨김 전역 설정 — 모든 메뉴 공용.
/// (rd 필드가 이미 한글독음 데이터라 변환기 없이 표시만 제어)
/// 기본 미표시(일본어앱 후리가나 토글과 같은 규칙, 2026-11-07). 켤 때 「힘들어도 독음을 보지 않고 익혀보세요」.
class KoReadingPrefs {
  KoReadingPrefs._();

  static const _key = 'show_ko_reading';
  static final ValueNotifier<bool> show = ValueNotifier<bool>(false);

  /// 한글 독음은 한국어 화자용 — 화면 언어가 한국어가 아니면 설정과 상관없이 보이지 않는다(베트남어앱과 같게, 2026-12-03).
  static bool get available => UiLang.code == 'ko';

  /// 지금 독음을 그릴지 — 설정이 켜져 있고 화면 언어가 한국어일 때만.
  static bool get visible => show.value && available;

  static Future<void> load() async {
    final p = await Prefs.getInstance();
    show.value = p.getBool(_key) ?? false;
  }

  static Future<void> toggle(BuildContext context) async {
    show.value = !show.value;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (show.value) {
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(tr('힘들어도 독음을 보지 않고 익혀보세요')),
          duration: const Duration(seconds: 3),
          backgroundColor: AppColors.sumi,
        ));
    }
    final p = await Prefs.getInstance();
    await p.setBool(_key, show.value);
  }
}

/// 앱바용 한글독음 토글 버튼 — 모든 메뉴 공통.
class KoReadingToggleAction extends StatelessWidget {
  const KoReadingToggleAction({super.key});

  @override
  Widget build(BuildContext context) {
    if (!KoReadingPrefs.available) return const SizedBox.shrink();
    final base = IconTheme.of(context).color ??
        Theme.of(context).colorScheme.onSurface;
    return ValueListenableBuilder<bool>(
      valueListenable: KoReadingPrefs.show,
      builder: (context, on, _) {
        final color = on ? base : base.withValues(alpha: 0.35);
        return IconButton(
          tooltip: on ? tr('한글독음 숨기기') : tr('한글독음 표시'),
          onPressed: () => KoReadingPrefs.toggle(context),
          icon: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              border: Border.all(color: color, width: 1.2),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              tr('한'),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: color,
                decoration: on ? null : TextDecoration.lineThrough,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 독음 텍스트 — 전역 설정이 꺼져 있으면 빈 위젯.
class KoReadingText extends StatelessWidget {
  const KoReadingText(
    this.reading, {
    super.key,
    this.style,
    this.textAlign,
  });

  final String reading;
  final TextStyle? style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: KoReadingPrefs.show,
      builder: (context, on, _) {
        if (!on || !KoReadingPrefs.available) return const SizedBox.shrink();
        // 독음은 소리 표기라 화면 언어로 옮기지 않는다(뜻풀이 묶음에 같은 글자의 뜻이 있어도) — material Text 로 그대로.
        return m.Text(reading, textAlign: textAlign, style: style);
      },
    );
  }
}
