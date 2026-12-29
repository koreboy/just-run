<h1 align="center">Just Run</h1>
<p align="center"><strong>Run a Python project from GitHub on Windows without setting up Python by hand.</strong></p>
<p align="center">Windows x64 &nbsp; · &nbsp; Korean desktop interface &nbsp; · &nbsp; 0.4 Preview</p>
<p align="center"><a href="https://github.com/koreboy/just-run/releases/tag/v0.4.0"><b>Download for Windows</b></a> &nbsp; · &nbsp; <a href="docs/README.ko.md">한국어 사용법</a> &nbsp; · &nbsp; <a href="https://github.com/koreboy/just-run/issues">Report an issue</a></p>

**0.5 development build** — The source and regenerated CMD include a 한국어 / English selector in the header. Choose a language while idle. The initial setup prompt follows Windows. Existing logs and project content keep their original language. The release linked above is still 0.4.

Paste a public repository URL or pick a local folder. Just Run makes a working copy and shows the scripts and dependencies it found. You decide whether to install packages and run the script in a fresh virtual environment.

![Illustrated Korean launcher with English instructions for trying the offline demo](docs/launcher.svg)

## First launch

1. Get **JustRun-Win64.exe** from the release. The preview is unsigned and has not been tested end to end on Windows. Compare the file hash with the release checksum using `Get-FileHash .\JustRun-Win64.exe` in PowerShell.
2. Open the EXE. Choose **Yes** to download [portable CPython 3.13.18](https://github.com/astral-sh/python-build-standalone/releases/tag/20261211) once, or **No** to cancel. Setup needs Windows PowerShell, tar.exe and a connection to GitHub. The launcher checks the 46 MB download against a pinned SHA-256 and reuses it under `%LOCALAPPDATA%\JustRun`. Your system PATH stays unchanged.
3. Select **데모 체험** (Try demo), review `main.py`, then select **설치 및 실행** (Install and run) and confirm. The built-in demo runs offline after setup.

![Recorded demo output from a Linux source run showing a successful virtual environment check](docs/demo.svg)

## Run your own project

| Action | Control | What to check |
| --- | --- | --- |
| Choose a project | **분석** (Analyze) or **폴더 선택** (Choose folder) | Use a URL like `https://github.com/owner/repo` or a local directory. GitHub downloads use a specific commit from the default branch. |
| Review the copy | **사본 열기** (Open copy) | Read the code and dependencies. Pick a top-level `main.py`, `app.py` or `run.py`. |
| Start | **설치 및 실행** (Install and run) | Confirm the source, entry point and package count. Output appears in the log. |
| Stop | **중지** (Stop) | This terminates only the direct process. Child processes may continue. |

> [!WARNING]
> **Run only code and dependencies you trust.** A virtual environment separates Python packages. The program still has your account's access to files and the network. Use a disposable virtual machine for unfamiliar code.

## Compatibility

- **Packages** — Simple package names with up to one version constraint per line in `requirements.txt`. Only wheels are installed. URLs, install flags and compound requirements are unsupported.
- **Projects** — Up to 48 MiB and 3,000 entries. Symlinks are rejected. Projects that need interactive standard input are unsupported. For private repositories, choose a local copy.
- **Cleanup** — Save any output you want to keep before removing old `run-*` folders in your home directory's `JustRun` folder. Each run creates a new environment.

<details>
<summary>Run from source or build the launcher</summary>

With Python and Tk installed, run these commands from the repository root. The sample command only lists detected setup files.

```sh
python -I app.py
python app.py sample
python -m unittest -v
```

Build the EXE with `python3 build_exe.py` on Debian x86-64 with GCC, libLLVM.so.19.1 and GNU ld supporting i386pep. Use `python build_windows.py` to regenerate the alternative CMD launcher.

</details>
