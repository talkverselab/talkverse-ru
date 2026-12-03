import 'package:flutter/material.dart' hide Text;
import '../core/tr_text.dart';

import '../core/l10n.dart';
import '../core/theme.dart';
import '../services/dialogue_service.dart';
import '../services/entitlement.dart';

/// 회화 편을 여는 화면의 잠금(PAYWALL_SPEC §2, 2026-12-03 · uk 공지 「목록만 잠그면 커리큘럼 길로 다 열린다」).
/// 편을 여는 화면(회화 읽기·커리큘럼 편 연습)이 본문 대신 이것을 보여 준다 — 어느 길로 들어와도 같은 판정.
/// 잠긴 편은 열람 기록을 남기지 않는다(화면 쪽에서 [Entitlement.dialogueLocked] 를 보고 건너뜀).
class EpisodeLockNotice extends StatelessWidget {
  final Dialogue dialogue;

  /// 결제 화면에서 돌아온 뒤 — 샀으면 화면이 본문으로 바뀌도록 부모가 다시 그린다.
  final VoidCallback onReturn;
  const EpisodeLockNotice({super.key, required this.dialogue, required this.onReturn});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.lock_outline, size: 44, color: AppColors.muted),
            const SizedBox(height: 12),
            Text(tr('이 회화는 이용권이 있으면 열려요'),
                textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.sumi)),
            const SizedBox(height: 6),
            Text(tr('무료는 왕초보 전부 · L1 절반 · L2~L4 다섯 편씩이에요'),
                textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.4)),
            const SizedBox(height: 18),
            FilledButton.icon(
              key: const ValueKey('episode-lock-paywall'),
              onPressed: () async {
                await Entitlement.showPaywall(context);
                onReturn();
              },
              style: FilledButton.styleFrom(backgroundColor: AppColors.beni, foregroundColor: Colors.white, shape: const StadiumBorder()),
              icon: const Icon(Icons.workspace_premium_outlined, size: 18),
              label: Text(tr('이용권 보기'), style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
          ]),
        ),
      );
}
