# Just Run · 0.4 Preview

Inspect a public GitHub repository or a local folder, review the project copy, then run a trusted Python entry point. The launcher has a Korean desktop interface. No sign-in, hosted service or AI key is required.

**Windows** — Open the unsigned JustRun-Win64.exe preview on Windows x64 and choose Yes (or use JustRun.cmd and press Y) to download the portable runtime (46.4 MB). Windows PowerShell, tar.exe and GitHub access are needed for setup. With Python already installed you can instead run `python -I app.py`. Try **데모 체험** (offline demo), then **설치 및 실행** (install and run) and confirm. To inspect the sample project, choose the `sample` folder.

**Safety** — A virtual environment separates packages only. The program and its dependencies run with your permissions, including file and network access. Review the copy and dependencies before running. Use a disposable virtual machine for unknown projects. Stop terminates the current direct process only.

## 빠른 시작

1. Windows x64에서 `JustRun-Win64.exe`를 두 번 클릭합니다. 코드 서명이 없는 시험판으로 Windows 실기기 검증 전입니다. 첫 실행에는 인터넷, Windows PowerShell 및 tar.exe가 필요합니다.
2. 안내를 읽고 예를 누르면 [Astral Python Build Standalone](https://github.com/astral-sh/python-build-standalone/releases/tag/20261211)에서 전용 CPython 3.13.18을 내려받아 SHA-256 대조 후 `%LOCALAPPDATA%\JustRun`에 풉니다. 아니요를 누르면 취소됩니다. 대체 실행 파일인 `JustRun.cmd`에서는 Y 또는 N을 입력합니다. 시스템 PATH 변경 없이 이후 같은 버전을 재사용합니다. 이 폴더를 삭제하면 다음 실행 때 다시 준비합니다. 기존 Python을 사용하려면 소스 폴더에서 `python -I app.py`를 실행합니다.
3. **데모 체험 → 설치 및 실행 → 확인** 순서로 진행합니다. 로그에서 ‘프로젝트 실행 성공!’과 ‘독립 패키지 환경: True’를 확인합니다.
4. 실제 사용 시에는 공개 저장소의 최상위 주소를 입력하고 **분석**을 누르거나 **폴더 선택**으로 로컬 프로젝트를 엽니다. 비공개 저장소는 내려받은 폴더를 선택합니다.
5. **사본 열기**로 코드와 설치 목록을 확인합니다. 신뢰하는 프로젝트에서만 실행 파일을 선택하고 **설치 및 실행**을 누릅니다.

## 지원 범위

| 항목 | 동작 |
| --- | --- |
| GitHub | 공개 저장소 기본 브랜치의 HEAD 커밋을 조회하고 해당 커밋의 압축 파일을 받습니다. 인증 없이 사용하므로 요청 한도가 있습니다. |
| 로컬 폴더 | 원본을 직접 실행하지 않고 사본을 만듭니다. .git, .venv, node_modules, .env 계열, .key, .pem 등은 제외합니다. |
| 실행 | 최상위 main.py, app.py, run.py 중 하나를 선택합니다. 표준 입력을 요구하는 프로그램은 지원하지 않습니다. |
| 패키지 | requirements.txt의 단순 패키지 이름과 단일 버전 조건을 지원합니다. 설치 가능한 휠이 없으면 중단합니다. |
| 분석 전용 | Python 진입점이 없는 Node.js, Rust, Go, Docker 등. URL 의존성, 설치 옵션, 복합 조건은 자동 설치하지 않습니다. |
| 크기 | 최대 48 MiB, 3,000개 항목. 심볼릭 링크가 포함되면 중단합니다. |

**주의** — 가상환경은 보안 샌드박스가 아닙니다. 프로그램과 패키지가 내 PC의 파일을 읽고 수정하거나 네트워크에 접근할 수 있습니다. 중지는 직접 실행한 프로세스에만 적용됩니다. 사본 및 실행 결과는 사용자 홈의 JustRun 폴더 아래에 유지됩니다. 다시 실행하면 새 가상환경이 생깁니다. 작업 종료 후 필요한 결과를 백업한 다음 사용하지 않는 run- 폴더를 삭제하세요.

## Development

Build the EXE with `python3 build_exe.py` on Debian x86-64 with GCC, libLLVM.so.19.1 and GNU ld supporting i386pep. Before publication, test first-run setup, cancellation, demo execution and offline relaunch on clean Windows x64.

Run from the repository root. The command-line path mode only lists local setup files. Unit tests use a simulated GitHub API response and two real offline virtual environments.

```sh
python app.py sample
python -m unittest -v
python build_windows.py
python package_app.py
```
