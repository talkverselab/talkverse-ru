import 'package:flutter/material.dart';

import 'embed.dart';

/// 단독 앱(러시아어 유니버스). 초기화·화면은 embed.dart — 통합 앱(Talkverse)도 같은 두 함수를 쓴다.
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const StartingView()); // 준비를 기다리는 동안 로고에 멈춰 보이지 않게 먼저 그린다(12-25)
  await embedInit(standalone: true);
  runApp(embedApp());
}
