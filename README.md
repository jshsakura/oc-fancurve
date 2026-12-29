# OC FanCurve

맥북 팬을 온도에 따라 부드럽게 조절하는 메뉴바 앱. macOS 기본 제어보다 일찍, 더 적극적으로 식힌다.

- 순간적으로 튀는 온도는 무시하고, 올라갈 땐 빠르게 내려갈 땐 천천히 움직인다.
- 모드: 기본(macOS), 조용, 균형, 시원, 최대
- 앱을 종료하면 팬 제어를 macOS에 돌려준다.

> **MacBook Pro 13" M1 (MacBookPro17,1), macOS 27에서만 확인했다.** 다른 기종은 동작하지 않을 수 있다.
> 팬을 직접 제어하는 도구이므로 사용에 따른 책임은 본인에게 있다.

## 설치

Xcode Command Line Tools가 필요하다. 설치 중 관리자 암호를 묻는다.

    git clone https://github.com/jshsakura/oc-fancurve.git
    cd oc-fancurve
    scripts/install.sh

제거는 `scripts/uninstall.sh`. 앱만 다시 빌드해 바꿀 때는 `scripts/build.sh && scripts/install-app.sh` (암호 불필요).

## 개발

    scripts/build.sh             # dist/ 에 빌드
    .build/release/selftest      # 커브와 제어 로직 테스트
    dist/fancurved --dry-run     # 팬에 쓰지 않고 실제 센서로 동작 확인

- `Sources/FanCore/Policy.swift`: 모드별 커브와 가감속. 취향 조절은 여기서.
- `Sources/fancurved`: root 데몬. 모드 변경과 해제 요청만 받고, 임의의 SMC 쓰기는 받지 않는다.
- `Sources/FanCurveApp`: 메뉴바 앱.

## 안전장치

- 앱을 종료하면 즉시, 비정상 종료면 15초 안에 팬을 macOS에 돌려준다.
- 잠자기, 데몬 종료, 센서 오류 때도 돌려준다.
- 목표 RPM은 SMC가 알려주는 최소~최대 범위를 벗어나지 않는다.

## SMC 키

`F0Md`(1=수동), `F0Tg`(목표 RPM), `F0Ac`(현재 RPM), `F0Mn`/`F0Mx`(범위).
`F0md`나 `Ftst`를 쓰는 기종은 지원하지 않는다.
