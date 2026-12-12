# LidAwake — macOS 덮개 닫기 잠자기 방지 메뉴 막대 유틸리티

macOS 상단 메뉴 막대에서 원클릭으로 켜고 끌 수 있는 초경량 네이티브(Swift + SwiftUI + AppKit) 유틸리티입니다.  
활성화하면 화면 밝기가 최하이거나 **맥북 덮개(화면)를 닫아도 잠자기에 들어가지 않고** AI 에이전트 세션, 터미널 작업, 백그라운드 프로세스가 계속 실행됩니다.

## 주요 기능

- **메뉴 막대 전용 초경량 앱 (`LSUIElement = true`)**: Dock 아이콘 없이 상단 메뉴 막대에 상주하며, 활성화/비활성화 아이콘 상태와 남은 타이머(`1:29`)를 한눈에 확인 가능
- **화면 꺼짐 + 덮개 닫기 잠자기 방지**:
  - `IOKit.pwr_mgt` (`kIOPMAssertionTypePreventUserIdleSystemSleep`)
  - `pmset -a disablesleep 1/0` (1회성 최소 권한 `/etc/sudoers.d/lidawake` 설정 지원 + `osascript` 관리자 인증 폴백)
  - **"지금 화면만 끄기"** (`pmset displaysleepnow`) 빠른 버튼 제공
- **정확한 카운트다운 타이머**: `endDate: Date` 기반 계산, 프리셋(무기한/30분/1시간/3시간/6시간/직접 입력), 실행 중 `+30분`/`+1시간`/`무기한 전환`, `@AppStorage` 저장
- **배터리 안전 차단**: `IOKit.ps` 실시간 모니터링 + 30초 폴백 폴링, 5%~50%(5% 단위, 기본 20%) 슬라이더, 배터리 사용 상태에서만 동작, 사전 경고(+5%/+10%/+15%) 및 중복 알림 방지
- **원격 알림 (iPhone / Discord / Telegram)**:
  - **Discord Webhook** (임베드)
  - **ntfy.sh / 자체 ntfy 서버** (iPhone 푸시, `Priority: high`, RFC 2047 UTF-8 헤더 인코딩)
  - **Telegram Bot API** (확장 옵션)
  - 모든 Webhook URL 및 토큰은 macOS **Keychain**에 저장
  - 배터리 차단/타이머 만료 시 `disablesleep 0` 복구 **직전**에 최대 4.5초 타임아웃으로 원격 알림을 우선 발송
- **로그인 시 자동 실행 (`SMAppService.mainApp`)** 및 **필수 Fail-Safe**(`applicationWillTerminate`, `SIGINT`/`SIGTERM`, 실행 시 `pmset -g` 상태 동기화)

## 빌드 및 실행 (유료 Apple Developer 인증서 불필요)

macOS 13 (Ventura) 이상, Xcode Command Line Tools (`xcode-select --install`) 환경에서 실행하세요.

```bash
# 1. 핵심 로직 단위 테스트 실행
swift test

# 2. 현재 맥 아키텍처로 .app 번들 빌드 및 ad-hoc 서명
./build_app.sh

# (선택) Apple Silicon + Intel 유니버설 바이너리 빌드
./build_app.sh --universal

# 3. 바로 실행
open build/LidAwake.app

# (권장) 로그인 시 자동 실행(SMAppService)을 위해 /Applications에 설치
./build_app.sh --install
open /Applications/LidAwake.app
```

> **참고**: macOS 게이트키퍼가 처음 실행을 막는 경우 Finder에서 `LidAwake.app`을 우클릭 → **열기**로 1회 실행하면 이후 정상 실행됩니다.

## 검증 및 테스트 체크리스트

1. **`SleepDisabled` 전환 확인**
   - 앱 팝오버에서 토글 ON 후 터미널에서 확인:
     ```bash
     pmset -g | grep SleepDisabled
     # 기대 출력: SleepDisabled        1
     ```
   - 토글 OFF 후 다시 확인:
     ```bash
     pmset -g | grep SleepDisabled
     # 기대 출력: SleepDisabled        0
     ```
   - `시스템 및 권한 설정` → **1회 권한 설정** 클릭 후 비밀번호 팝업 없이 즉시 토글되는지 및 `/etc/sudoers.d/lidawake` 생성 확인 (`sudo -l /usr/bin/pmset -a disablesleep 0`).

2. **타이머 카운트다운 및 자동 만료 원복 확인**
   - 유지 시간을 `직접 입력`(예: 0시간 5분) 또는 `30분`으로 선택하고 활성화.
   - 메뉴 막대 아이콘 옆 남은 시간 표시 및 팝오버 상단 `HH:MM:SS` 카운트다운, `+30분`/`+1시간`/`무기한 전환` 동작 확인.
   - 만료 시 자동으로 OFF + `pmset -g | grep SleepDisabled`가 `0`으로 원복되고 macOS 로컬 알림 및 원격 알림이 도착하는지 확인.

3. **배터리 슬라이더 저장 및 자동 해제 확인**
   - 배터리 안전 차단 슬라이더 값을 조정(예: `30%`) 후 앱 재실행 시 값이 유지되는지 확인.
   - 전원 어댑터를 분리한 상태에서 현재 배터리 잔량 이상으로 기준치를 잠시 올려(또는 실제 방전 시) 자동 해제 및 `SleepDisabled 0` 원복 확인.

4. **원격 알림(Discord / ntfy / Telegram) 테스트 및 차단 직전 전송 확인**
   - 팝오버 → **원격 알림** → **채널 상세 설정...** 에서 Discord Webhook URL 및/또는 ntfy 토픽 URL(`https://ntfy.sh/<비밀토픽>`) 입력 후 **Keychain 저장** 및 **테스트 알림 보내기** 클릭.
   - 성공 메시지(`HTTP 200/204`)와 실제 Discord 채널·아이폰 ntfy 푸시 수신 확인.
   - 배터리 차단 또는 타이머 만료 발생 시 잠자기 복구 전에 알림이 정상 도착하는지 확인.

5. **로그인 시 자동 실행 확인**
   - `./build_app.sh --install`로 `/Applications/LidAwake.app` 설치 후 실행.
   - `시스템 및 권한 설정` → **로그인 시 자동 실행** 토글 ON 후 macOS **시스템 설정 > 일반 > 로그인 항목**에 `LidAwake` 등록 여부 확인.

6. **앱 종료 시 Fail-Safe 원복 확인**
   - 잠자기 방지 ON 상태에서 팝오버 하단 **앱 종료 (안전 원복)** 클릭(또는 터미널에서 `kill -TERM <PID>`).
   - 종료 직후 `pmset -g | grep SleepDisabled`가 `0`으로 원복되었는지 확인.
