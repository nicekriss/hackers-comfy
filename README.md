# Hackers ComfyUI Course Environment Tool

해커스 ComfyUI 강의 촬영 기준 환경을 재현하기 위한 설치 도구입니다.

## 설치 흐름

1. `강의환경_설치도구_실행.bat`을 실행합니다.
2. 설치할 로컬 드라이브를 선택합니다.
3. `0번 실행하기`로 Stability Matrix `v2.15.7`을 선택한 드라이브의 `SM` 폴더에 받습니다.
   - 예: `D:\SM`, `C:\SM`
4. Stability Matrix에서 ComfyUI `0.17.0`을 설치합니다.
5. `1번 실행하기`로 ComfyUI 본체와 커스텀노드 버전을 강의 기준으로 고정합니다.
   - 포터블 구조에서는 보통 `선택드라이브:\SM\Data\Packages\ComfyUI`에 설치됩니다.
   - 기존 설치가 있으면 `ComfyUI2`처럼 뒤에 숫자가 붙을 수 있으며, 도구가 자동으로 찾습니다.
6. `2번 실행하기`로 설치 상태를 확인합니다.

## 고정 버전

- Stability Matrix: `v2.15.7`
- ComfyUI: `0.17.0`
- Custom Nodes: `15개`

## 주의

강의 실습 중에는 Stability Matrix 또는 ComfyUI Manager에서 전체 업데이트를 누르지 않습니다.
이 도구는 최신 환경이 아니라 강의 촬영 당시 환경을 재현하기 위한 도구입니다.

자세한 내용은 `강의환경_설치_가이드.pdf`를 확인하세요.
