# DearShot iOS

DearShot은 장소별 구도를 카메라 위에 가이드로 띄워주는 촬영 앱입니다. iOS 버전은 SwiftUI와 AVFoundation으로 구현하고, Android 버전과 같은 운영 카탈로그를 사용합니다.

## 실행

- Xcode 16 이상에서 `DearShot.xcodeproj`를 엽니다. 배포 대상은 iOS 17 이상입니다.
- 시뮬레이터에서 장소별 카탈로그 탐색, 예시 사진 보기, 가이드 적용을 확인할 수 있습니다.
- 실제 촬영은 Xcode의 **Signing & Capabilities**에서 개발 팀을 지정한 뒤 카메라가 있는 iPhone에서 실행합니다.
- 카탈로그는 `https://api.dearshot.kr/api/v1/`을 사용합니다. 앱 언어에 따라 한국어·영어 카탈로그를 요청합니다.

## 구현 범위

- 장소 선택 → 예시 사진 및 촬영 설명 → 구도 적용
- 카메라 프리뷰, 전후면 전환, 플래시, JPEG 촬영
- SVG·래스터 가이드의 표시, 숨기기, 드래그·핀치, 초기화
- 이번 실행에서 촬영한 사진 목록, 좌우 스와이프, iOS 사진 앱 내보내기
- 한국어·영어 UI와 언어별 개인정보처리방침 링크

자동 장면 인식·추천, 첫 컷 AI 피드백, 로그인·인증, Amplitude는 후속 구현 범위입니다.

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
  -destination 'platform=iOS Simulator,name=<설치된 iPhone 시뮬레이터>' \
  -parallel-testing-enabled NO test
```

UI 테스트는 운영 공개 카탈로그에서 구도를 골라 적용하고, 예시 사진과 가이드 조정 화면을 엽니다. 네트워크 연결이 필요합니다. 카메라 하드웨어와 사진 앱 내보내기는 iPhone에서 확인합니다.
