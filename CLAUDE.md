# CLAUDE.md — talkverselab/talkverse-ru

이 폴더에서 작업하는 모든 세션이 먼저 읽는 규칙. **빌드·배포를 건드리기 전에 반드시 확인할 것.**

## 1. 서명 (가장 자주 사고 나는 곳)

이 앱은 GitHub 릴리스로 **앱 안에서 스스로 업데이트**한다.
폰에 이미 깔린 앱과 **서명 키가 같아야만** 덮어쓰기 설치가 된다.

### 쓰는 키 — 새로 만들지 말 것

- 폰에 깔린 앱과 같은 키: 로컬 `~/.android/debug.keystore`
  (alias `androiddebugkey`, store/key 비밀번호 `android`)
- SHA-1 `9C:C4:BC:93:26:38:BE:43:A3:98:2D:F2:0B:71:C4:75:02:88:47:6B`
- 같은 키가 리포 시크릿 **`ANDROID_DEBUG_KEYSTORE_BASE64`** 에 base64로 들어 있고, CI가 이걸 복원해 서명한다.
- 로컬에서 릴리스 빌드할 때도 같은 키를 쓴다. `android/key.properties`가 없으면 이렇게 만든다:

```bash
cp ~/.android/debug.keystore android/app/signing-key.jks
printf 'storePassword=android\nkeyPassword=android\nkeyAlias=androiddebugkey\nstoreFile=signing-key.jks\n' > android/key.properties
```

### 절대 하지 말 것

- **새 키스토어를 만들지 말 것.** 서명이 바뀌면 폰에서 앱을 지웠다 다시 깔아야 하고, **학습 기록이 전부 사라진다.**
- CI의 `Restore signing key` 단계를 지우거나, `build.gradle.kts`의 release 서명을
  `signingConfigs.getByName("debug")` 로 되돌리지 말 것.
  GitHub 러너는 빌드할 때마다 debug 키를 **새로 만들어** 서명이 매번 달라진다.
  (2026-09-10에 실제로 겪은 문제 — 17개 앱 설치가 전부 `INSTALL_FAILED_UPDATE_INCOMPATIBLE`로 실패했다.)
- `android/key.properties`, `android/app/signing-key.jks`를 커밋하지 말 것 (`.gitignore`에 있음).

### 설치가 실패하면

```
INSTALL_FAILED_UPDATE_INCOMPATIBLE: signatures do not match
```

→ 앱을 지우지 말고 **서명부터 확인**한다:

```bash
apksigner verify --print-certs <apk> | grep SHA-1   # 9cc4bc932638be43a3982df20b71c4750288476b 여야 한다
```

## 폰에 설치할 때 (PC에서 케이블로)

폰에 **듀얼 메신저 프로필(user 95)** 과 보안 폴더(user 150)가 있다. `adb install` 은 프로필을 지정하지 않으면
**모든 프로필에 설치**해서 앱 아이콘이 두 개(파란 말풍선 배지 달린 복제본)가 생긴다. 반드시 기본 프로필만 지정한다:

```bash
adb -s R3CY20HDN2K install --user 0 -r <apk>
```

(2026-09-11에 24개 앱이 전부 두 개씩 깔려 있던 것을 정리함. 앱 안의 「앱 업데이트」로 설치하면 이 문제는 생기지 않는다.)

## 2. 배포 흐름

- `master`(또는 기본 브랜치) 푸시 → GitHub Actions(`.github/workflows/release.yml`)가
  서명된 APK와 `latest.json`을 `latest` 릴리스에 올린다.
- **빌드 번호 = 워크플로 실행 번호**(`--build-number=${{ github.run_number }}`).
  앱은 자기 빌드 번호와 `latest.json`의 `build`를 견주어 새 빌드를 판단한다.
  로컬 `flutter build apk`로 만든 APK는 pubspec의 작은 번호를 써서 앱이 늘 "새 빌드 있음"으로 보인다 — 정상.
- `**.md`만 고친 푸시는 빌드하지 않는다(`paths-ignore`). 헛된 업데이트 알림 방지.
- **폰 업데이트**: 앱 → 설정(프로필) 화면 → **「앱 업데이트」** → 내려받아 설치. 케이블·adb 불필요.
  첫 설치 때 「출처를 알 수 없는 앱 설치」 허용이 한 번 필요하다(안드로이드 강제).

관련 파일: `lib/services/update_service.dart`, `lib/screens/update_screen.dart`,
`android/app/src/main/kotlin/**/MainActivity.kt`(설치 메서드 채널),
`android/app/src/main/res/xml/file_paths.xml`, `.github/workflows/release.yml`

구현 안내서: https://github.com/talkverselab/talkverse-th/blob/master/docs/in-app-update-via-github.md

## 3. 리포

- 이름은 **`talkverselab/talkverse-<언어코드>`** 로 통일(2026-09-10). 옛 이름(`ru-universe` 등)은 리다이렉트되지만
  remote는 새 이름으로 바꿔 둘 것: `git remote set-url origin https://github.com/talkverselab/talkverse-ru.git`
- **공개(PUBLIC) 저장소**다. 앱이 토큰 없이 APK를 받으려면 공개여야 한다.
- 다운로드 허브: https://github.com/talkverselab/talkverse-releases

## 4. 공개 저장소라서 지킬 것

- **출처를 드러내지 말 것.** 자막·말뭉치 제공처 이름(스트리밍 서비스, 공개 자막 데이터셋 등), 책 이름·쪽수,
  드라마·영화 제목을 코드·에셋·문서·파일명·화면 문구 어디에도 남기지 않는다.
- 저작권 있는 원문(자막 대본, 원서 전사)을 리포에 넣지 않는다. 단어·빈도 통계만 쓰고 문장은 자체 제작한다.
- 새 파일을 추가할 때 위 두 가지를 먼저 확인할 것. 한 번 공개 커밋되면 히스토리에 남는다.

## 2026-09-11 — es형 템플릿으로 재구축

이 앱은 `talkverse/de`(es형 템플릿)를 바탕으로 **다시 지었다.** 화면·DB·기능은 de·es·fr 등 8개 앱과 같다
(회화 · 문법 · 문장 카드 · 말하기 · 청크 검색 · 단어 · 표현 · 빈도 단어 · 단어 카드 · 앱 업데이트).

- **이전 코드·자산은 `talkverse/_legacy/ru/`** 에 그대로 있다(리포 밖). git 이력에도 남아 있다.
- 옮긴 콘텐츠: 러시아어 회화 18편(144턴, 편마다 반전) · 단계별 예문 35 · 기초 명사 50.
  (외부 강의 자료에서 가져온 문장 600 — 문법 2~7강·표현 — 은 2026-11-02 저작권 정리로 삭제. 표현·문법은 자체 제작으로 다시 채운다.)
- 콘텐츠 이전 스크립트: `_update_kit/migrate_content.py`, 재구축: `_update_kit/rebuild_app.py`.
- 대상어 문장 칸 이름은 템플릿 그대로 `es` 다. 언어와 무관하게 "대상어"로 읽는다.
- 화면 코드는 8개 앱 공용 키트(`_update_kit/port6/`)에서 왔다. 고칠 일이 있으면 키트를 고쳐 다시 배포한다.

## 5. 화면 언어 (22개 언어) — 2026-12-03 베트남어앱 방식으로 바꿈

- 처음 켤 때 언어를 고르고(`UiLangSelectScreen`, `embed.dart` 의 `_FirstLang`), 프로필 · 설정 → 「화면 언어」에서 바꾼다.
  값은 `UiLang`(`lib/core/ui_lang.dart`, 설정 키 `ru_ui_lang`). 옛 `app_lang`(ko/en/ja/zh 순환)은 처음 한 번 옮긴다(zh → zh-Hant).
  바뀌면 `MaterialApp` key 가 바뀌어 앱 전체가 새로 그려진다.
- **UI 문구는 그대로 `tr('한국어')` / `trf('{0}개', [n])`**(`lib/core/l10n.dart`, 이제 UiLang 을 부름). 거의 모든 화면이
  `import 'package:flutter/material.dart' hide Text;` + `core/tr_text.dart` 의 `Text` 를 써서 감싸지 않은 한국어 문장도 묶음에 있으면 옮긴다.
- 번역 = 서버 원고 묶음 `assets/data/i18n/<코드>.json`(빌드 없이 `tools/script_publish.py --publish` 로 고칠 수 있음).
  새 문구: `python3 tools/i18n/extract_ui.py` → `python3 tools/i18n/todo_ui.py`(남은 것 `data/i18n/todo/<코드>.json`) →
  번역(지침 `data/i18n/TRANSLATE_BRIEF.md`, 결과 `data/i18n/todo_out/<코드>.json`) → `todo_ui.py --merge <코드>` → `tools/i18n/pack_ui.py`.
  번역 원고 = `data/i18n/tr/<코드>.json`. 옛 `l10n_dict.dart`(en·ja·zh 사전)는 지우고 그 번역을 원고에 옮겼다.
- **학습 자료 뜻풀이**(회화 뜻·낱말 뜻·문법·언어감각 설명, 2026-12-03 vi 방식): `python3 tools/i18n/extract_content.py`(원본 `data/i18n/content_src/<갈래>.json`, 독음·_meta 제외) →
  `tools/i18n/todo_content.py [코드]`(할 일 `data/i18n/content_todo/<코드>/cN.json`) → 번역(지침 `data/i18n/TRANSLATE_CONTENT_BRIEF.md`, 결과 `content_todo_out/<코드>/cN.json`) →
  `todo_content.py --merge <코드>`(원고 `data/i18n/content_tr/<코드>/<갈래>.json`) → `tools/i18n/pack_content.py --upload`(R2 `script/ru/i18n_content/<코드>.json`, 앱이 고른 언어만 ETag 로 받음 — script_publish 불필요).
  독음 줄은 옮기지 않는다(`KoReadingText` = material Text). 언어감각 색칠 문장은 `markedSpans(UiLang.tr(ko))`.
- `tr()` 은 const 가 아니다 — `const Text(tr(...))` 는 컴파일 오류. 한국어를 그대로 `const Text('…')` 로 쓰면 그림자 Text 가 옮겨 준다.

## 6. 갤럭시·아이폰 공용 인터페이스 — 2026-09-12

- 플랫폼 판단은 `lib/core/platform.dart` 의 `isIOS` / `isAndroid` 만 쓴다(`dart:io` Platform 직접 호출 금지 — 웹·테스트에서 깨짐).
- **화면 아래 고정 버튼·목록 바닥 여백은 `bottomInset(context)` 를 더한다**
  (`EdgeInsets.fromLTRB(16, 8, 16, 24 + bottomInset(context))`). 아이폰 홈 인디케이터(34pt)·갤럭시 제스처 바에 가려지지 않게.
  새 화면을 만들 때도 같은 규칙.
- 글자 확대 상한 1.2배(`main.dart` builder) — 아이폰 Dynamic Type 로 타일이 깨지는 것 방지.
- iOS 오디오: `TtsService` 와 `AudioService` 가 iOS 에서 재생 카테고리(playback)를 잡는다 — 무음 스위치에서도 소리가 난다. 지우지 말 것.
- 「앱 업데이트」 타일은 Android 전용(APK 설치 채널). iOS 는 TestFlight 안내 타일이 대신 나온다. `UpdateService.install` 은 Android 에서만 호출.

## 7. iOS 빌드 — 초안 (2026-09-12)

- `.github/workflows/ios-build.yml`: 푸시마다 GitHub macOS 러너가 **서명 없는** IPA 를 아티팩트로 올린다(동작 확인용).
- `.github/workflows/ios-testflight.yml`: 리포 Variables `IOS_TESTFLIGHT_ENABLED=true` 일 때만 돈다.
  Apple Developer Program(유료) 활성화 → App Store Connect API 키 → `tools/ios/make_ios_cert.py` 로 인증서·시크릿 생성 → 시크릿 등록.
  절차: `docs/ios-build-and-testflight.md`.
- `ios/Runner/Info.plist` 에 마이크·음성 인식 권한 문구가 있다(말하기 연습). 지우면 iOS 에서 크래시.
- `release.yml`(Android) 은 `ios/**`·`docs/**`·`tools/**` 만 바뀐 푸시는 건너뛴다.

## 7-1. 통합 앱 연결 · 패키지 이름 (2026-11-09)

- 안드로이드 `applicationId`·`namespace` = **`com.talkverse.russian_universe`**(옛 `com.example.russian_universe` 에서 변경 — 폰의 옛 앱과 다른 앱으로 깔린다, 서명 키는 §1 그대로). iOS 번들 `com.talkverse.russianUniverse`.
- Talkverse 통합 앱(`~/talkverse/talkverse-app`)이 이 저장소를 패키지 `russian_universe` 로 가져간다: `lib/embed.dart`(`embedInit`·`embedApp`), 에셋은 `assetPath()`, 설정 키는 `Prefs`(접두 `ru_`), 계정 clientId = 통합 앱 `talkverse` / 단독 `ru`, 콜백 `talkverse.ru://auth`, 통합 앱에선 결제 스트림을 통합 앱이 넘김(`Purchase.ownStream`). 안내서 `~/talkverse/talkverse-app/EMBED_GUIDE.md`. 통합 앱은 이 세션에서 고치거나 빌드하지 않는다.
- 결제 화면 `lib/screens/paywall_screen.dart`(가격 `~/talkverse/PRICING.md`, 상품 `lang_ru_*`·`all_*`), 지금 잠긴 기능 없음.

## 8. Zealot 무선 설치 (apps.talkverse.uk) — 2026-10-11

- **Zealot 앱이름: 러시아어유니버스** (앱 표시 이름 그대로. 2026-10-11 정함 — 그전에 Zealot 에 올린 적 없음. 바꾸면 Zealot 에 다른 앱이 새로 생긴다.)
- 올리기: `bash tools/zealot_push.sh ["변경 내용 한 줄"]` — `build/app/outputs/flutter-apk/` 의 가장 최근 release APK 를
  `~/bin/zealot-upload` 로 올린다(빌드는 하지 않음. 변경 내용을 안 주면 최근 커밋 제목). 서명 SHA-1 이 §1 값과 다르면 올리지 않는다.
- **덮어 설치 상태(2026-10-11 확인)**: 서명 = `android/key.properties` + `android/app/signing-key.jks` 가 이미 있고 §1 과 같은 키(SHA-1 `9C:C4:…:47:6B`, 스페인어 앱의 확인된 키 파일과 동일) — 단 **맥미니의 `~/.android/debug.keystore` 는 다른 키**라서 §1 의 `cp ~/.android/debug.keystore …` 를 맥미니에서 다시 실행하면 안 된다. 버전 코드 = `pubspec.yaml` `0.1.0+1` 인데 폰에 깔린 CI 빌드는 4(릴리스 워크플로 실행 번호)이므로, 맥에서 빌드할 때는 `--build-number=<5 이상, CI 실행 번호보다 큰 값>` 을 줘야 덮어 설치된다.
