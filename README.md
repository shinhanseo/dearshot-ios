# DearShot iOS

DearShot은 장소별 구도를 카메라 위에 가이드로 띄워주는 촬영 앱입니다. iOS 버전은 SwiftUI와 AVFoundation으로 구현하고, Android 버전과 같은 운영 카탈로그를 사용합니다.

## 실행

- Xcode 16 이상에서 `DearShot.xcodeproj`를 엽니다. 배포 대상은 iOS 17 이상입니다.
- 시뮬레이터에서 장소별 카탈로그 탐색, 예시 사진 보기, 가이드 적용을 확인할 수 있습니다.
- 실제 촬영은 Xcode의 **Signing & Capabilities**에서 개발 팀을 지정한 뒤 카메라가 있는 iPhone에서 실행합니다.
- 카탈로그는 `https://api.dearshot.kr/api/v1/`을 사용합니다. 앱 언어에 따라 한국어·영어 카탈로그를 요청합니다.

## 구현 범위

- 장소 선택 → 예시 사진 및 촬영 설명 → 구도 적용
- 카메라 프리뷰, 전후면 전환, 플래시, 탭 초점과 노출, 줌 프리셋과 핀치, JPEG 촬영
- 큰 예시 사진이 상단 썸네일로 접히는 전환
- AI 동의 후 안정된 프레임 한 장을 분석해 자동 추천, 최대 세 후보 탐색, 첫 컷 피드백
- SVG·래스터 가이드의 표시, 숨기기, 드래그·핀치, 초기화
- 이번 실행에서 촬영한 사진 목록, 좌우 스와이프, iOS 사진 앱 내보내기
- 한국어·영어 UI와 언어별 개인정보처리방침 링크

첫 실행에서 로그인 화면을 보여주고, 로그인 없이 카메라로 들어갈 수 있습니다. 계정 설정은 Apple 로그인과 앱 언어에 따른 카카오·Google 로그인, 로그아웃, 회원 탈퇴를 지원합니다. 로그인 버튼을 사용하려면 아래 설정이 필요합니다.

자동 추천의 온디바이스 분석은 Apple Vision의 이미지 분류와 사람·동물 검출을 사용합니다. 스캔은 장소 후보 확률과 피사체를 표시합니다. 서버가 추천을 주지 못했을 때 신뢰도 높은 장소에 한해 해당 장소의 카탈로그 구도를 제공합니다. Android의 Places365·YOLOX 모델과 분석 결과는 다를 수 있습니다.

## iOS 로그인 설정

`Config/Local.xcconfig`를 만들어 필요한 공급자 설정을 지정합니다.

```xcconfig
DEARSHOT_APPLE_SIGN_IN = YES
CODE_SIGN_ENTITLEMENTS = Config/AppleSignIn.entitlements
DEARSHOT_GOOGLE_CLIENT_ID = YOUR_IOS_CLIENT_ID
DEARSHOT_GOOGLE_SERVER_CLIENT_ID = YOUR_BACKEND_WEB_CLIENT_ID
DEARSHOT_GOOGLE_CALLBACK_SCHEME = YOUR_REVERSED_IOS_CLIENT_ID
DEARSHOT_KAKAO_APP_KEY = YOUR_KAKAO_NATIVE_APP_KEY
DEARSHOT_KAKAO_CALLBACK_SCHEME = kakaoYOUR_KAKAO_NATIVE_APP_KEY
```

- Apple Developer에서 `com.hanseo.dearshot.ios`의 Sign in with Apple 기능이 활성화된 프로필을 사용합니다. 서버에는 Apple 코드 교환 및 철회용 설정과 DB 마이그레이션이 필요합니다.
- Google은 같은 번들 ID로 등록된 iOS OAuth 클라이언트와 서버가 검증하는 기존 Web OAuth 클라이언트가 필요합니다.
- 카카오는 기존 카카오 앱에 iOS 번들 ID를 등록합니다.
- 카카오·Google은 앱의 표시 언어에 따라 하나를 제공합니다. 운영 배포 전 한·영 각각 Apple 버튼과 해당 공급자의 실기기 로그인·탈퇴를 확인합니다.
- Apple 개인 키 및 토큰 암호화 키는 서버 전용입니다.

## Amplitude 설정

`Config/Local.xcconfig`에 개발용 `DEARSHOT_AMPLITUDE_DEBUG_API_KEY`와 운영용 `DEARSHOT_AMPLITUDE_RELEASE_API_KEY`를 각각 지정합니다. 키를 설정한 빌드는 Android와 같은 구도 탐색·적용·촬영 이벤트 다섯 개를 보냅니다.

## 코드 구조

| 위치 | 책임 |
| --- | --- |
| `DearShot/App` | 화면 시작점, 의존성 구성, 공통 색상 |
| `DearShot/Domain` | 카탈로그 모델과 조회 인터페이스 |
| `DearShot/Data` | URLSession API 구현, 사진 파일 저장과 Photos 내보내기 |
| `DearShot/Camera` | 전용 큐의 AVFoundation 세션 및 촬영, SwiftUI 프리뷰 연동 |
| `DearShot/Features` | 화면 상태, 카탈로그 선택, 촬영 화면과 가이드, 사진 목록 |

카탈로그 화면 모델은 `CompositionCatalog`에 의존합니다. HTTP 세부사항은 `RemoteCompositionCatalog`에서 관리하고, 카메라 장치 상태와 촬영 요청은 `CameraService`의 직렬 큐에서 처리합니다.

## 확인

```sh
xcodebuild -project DearShot.xcodeproj -scheme DearShot \
  -destination 'platform=iOS Simulator,name=<설치된 iPhone 시뮬레이터>,arch=arm64' \
  -parallel-testing-enabled NO ARCHS=arm64 ONLY_ACTIVE_ARCH=YES test
```

UI 테스트는 운영 공개 카탈로그에서 구도를 골라 적용하고, 예시 사진과 가이드 조정 화면을 엽니다. 네트워크 연결이 필요합니다. 카메라 하드웨어와 사진 앱 내보내기는 iPhone에서 확인합니다.
