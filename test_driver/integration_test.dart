import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

/// 화면 확인 스크린샷용 드라이버. 테스트가 `binding.takeScreenshot(이름)` 을 부르면 `SHOT_DIR`(없으면 build/shots)에 PNG 로 쓴다.
/// 기기 로그의 `SHOT:<이름>` 줄은 그대로 찍어 두어 호스트 스크립트(tools/pane_shots.py)가 simctl 로 찍는 옛 방식도 쓸 수 있다.
Future<void> main() => integrationDriver(
      onScreenshot: (name, bytes, [args]) async {
        final f = File('${Platform.environment['SHOT_DIR'] ?? 'build/shots'}/$name.png');
        await f.create(recursive: true);
        await f.writeAsBytes(bytes);
        return true;
      },
    );
