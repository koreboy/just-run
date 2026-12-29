@echo off & goto :just_run
r"""
:just_run
setlocal EnableExtensions DisableDelayedExpansion
title Just Run - Windows x64
set "JR_SELF=%~f0"
set "JR_DIR=%LOCALAPPDATA%\JustRun"
set "JR_HOME=%JR_DIR%\cpython-3.13.18-20261211"
set "JR_PY=%JR_HOME%\python\python.exe"
set "JR_SHA=b2beeb6595d743546592a04c476f80b0f840073c04f281993b07499f7c80fa9e"
set "JR_URL=https://github.com/astral-sh/python-build-standalone/releases/download/20261211/cpython-3.13.18%%2B20261211-x86_64-pc-windows-msvc-install_only.tar.gz"
if not defined LOCALAPPDATA goto failed
if exist "%JR_PY%" goto launch
if /i "%PROCESSOR_ARCHITECTURE%"=="AMD64" goto setup
if /i "%PROCESSOR_ARCHITEW6432%"=="AMD64" goto setup
echo This build requires Windows x64.
goto failed
:setup
echo Just Run - first start
echo Download a private Python runtime from Astral on GitHub? [46.4 MB]
echo Location: "%JR_HOME%"
echo This will not change your system PATH.
"%SystemRoot%\System32\choice.exe" /C YN /M "Continue"
if not "%errorlevel%"=="1" exit /b 1
if not exist "%SystemRoot%\System32\tar.exe" goto failed
cd /d "%SystemRoot%\System32" || goto failed
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -Command "$ErrorActionPreference='Stop'; $ProgressPreference='SilentlyContinue'; [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12; $tmp=Join-Path $env:JR_DIR ([guid]::NewGuid().ToString()); $null=[IO.Directory]::CreateDirectory($tmp); try { $zip=Join-Path $tmp 'runtime.tar.gz'; Write-Host 'Downloading Python runtime...'; Invoke-WebRequest -UseBasicParsing -Uri $env:JR_URL -OutFile $zip -TimeoutSec 240; if ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne $env:JR_SHA) { throw 'SHA-256 verification failed' }; Write-Host 'Verified. Preparing runtime...'; & (Join-Path $env:SystemRoot 'System32\tar.exe') -xzf $zip -C $tmp; if ($LASTEXITCODE -ne 0) {throw 'Extraction failed'}; Remove-Item -LiteralPath $zip; $py=Join-Path $tmp 'python\python.exe'; & $py -I -c 'import tkinter,venv,ensurepip'; if ($LASTEXITCODE -ne 0) {throw 'Missing runtime components'}; [IO.Directory]::Move($tmp,$env:JR_HOME) } finally { if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force } }"
if errorlevel 1 goto failed
:launch
echo Starting Just Run...
"%JR_PY%" -I -X utf8 -x "%JR_SELF%"
if errorlevel 1 goto failed
exit /b 0
:failed
echo Just Run could not start. Check the error above, Windows tar and GitHub access.
pause
exit /b 1
"""
"""Just Run 0.5 — inspect first, run trusted Python projects only."""
import argparse
import locale
import io
import json
import os
from pathlib import Path
import queue
import re
import shutil
import stat
import subprocess
import sys
import tempfile
import threading
import urllib.error
import urllib.request
import zipfile
from dataclasses import dataclass

def default_language():
    if os.name == "nt":
        import ctypes
        return "ko" if ctypes.windll.kernel32.GetUserDefaultUILanguage() & 1023 == 18 else "en"
    return "ko" if (locale.getlocale()[0] or "").lower().startswith("ko") else "en"


LANG = default_language()


def tr(ko, en):
    return ko if LANG == "ko" else en


BASE = Path.home() / "JustRun"
LIMIT = 48 * 1024**2
MANIFESTS = ("package.json", "requirements.txt", "pyproject.toml", "Cargo.toml",
             "go.mod", "Dockerfile", "setup.py", "Pipfile", "environment.yml")
ENTRIES = ("main.py", "app.py", "run.py")
OMIT = {".git", ".venv", "venv", "node_modules", "__pycache__", ".ssh", ".aws"}
DEMO = """print('Just Run | Demo')
print('프로젝트 실행 성공!')
import sys
print('Python', sys.version.split()[0])
print('독립 패키지 환경:', sys.prefix != sys.base_prefix)
"""


def demo_code():
    return tr(DEMO, DEMO.replace("프로젝트 실행 성공!", "Project started successfully!")
                  .replace("독립 패키지 환경:", "Virtual environment:"))


def inspect(folder):
    root = Path(folder)
    if not root.is_dir():
        raise ValueError(tr("프로젝트 폴더가 없습니다.", "Project folder not found."))
    return [p for p in MANIFESTS if (root / p).is_file()]


def repository(url):
    m = re.fullmatch(r"https://github[.]com/([a-zA-Z0-9-]+)/([A-Za-z0-9_.-]+)/?", url)
    if not m:
        raise ValueError(tr("https://github.com/소유자/저장소 형식의 공개 주소를 넣어 주세요.", "Enter a public URL such as https://github.com/owner/repository."))
    name = m[2].removesuffix(".git")
    if not name.strip(".") or name.endswith("."):
        raise ValueError(tr("저장소 이름을 확인하세요.", "Check the repository name."))
    return m[1] + "/" + name


def download(url):
    req = urllib.request.Request(url, headers={"User-Agent": "JustRun-Desktop/0.5"})
    try:
        with urllib.request.urlopen(req, timeout=25) as res:
            data = res.read(LIMIT + 1)
    except urllib.error.HTTPError as e:
        reason = {404: tr("주소가 잘못됐거나 비공개 저장소입니다.", "Wrong URL or private repository."),
                  403: tr("접근 제한 또는 GitHub 요청 한도에 도달했습니다.", "Access denied or GitHub rate limit reached."),
                  429: tr("잠시 후 다시 시도하세요.", "Try again later.")}.get(e.code, tr("다운로드에 실패했습니다.", "Download failed."))
        raise ValueError(f"GitHub {e.code} · {reason}") from e
    if len(data) > LIMIT:
        raise ValueError(tr("다운로드 한도 48 MiB를 초과했습니다.", "Download exceeds 48 MiB."))
    return data


def allowed(parts):
    return not any(p.lower() in OMIT or p.lower().startswith(".env")
                   or p.lower().endswith((".key", ".pem")) for p in parts)


def unpack(data, root):
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        files = z.infolist()
        if len(files) > 3000 or sum(i.file_size for i in files) > LIMIT:
            raise ValueError(tr("압축 해제 한도 초과 (3,000개, 48 MiB)", "Archive exceeds 3,000 entries or 48 MiB."))
        for i in files:
            parts = i.filename.rstrip("/").split("/")
            for p in parts:
                if (not p or p.endswith((" ", ".")) or re.search(r'[\\:*?"<>|\x00-\x1f]', p)
                        or re.match(r"(?i)^(con|prn|aux|nul|com[0-9¹²³]|lpt[0-9¹²³]) *(\.|$)", p)):
                    raise ValueError(tr("지원하지 않는 압축 경로입니다.", "Unsupported archive path."))
            if stat.S_ISLNK(i.external_attr >> 16):
                raise ValueError(tr("심볼릭 링크가 포함된 저장소는 지원하지 않습니다.", "Repositories with symbolic links are unsupported."))
            if i.is_dir() or not allowed(parts):
                continue
            dest = root.joinpath(*parts)
            dest.parent.mkdir(parents=True, exist_ok=True)
            with z.open(i) as src, dest.open("xb") as out:
                shutil.copyfileobj(src, out)
    children = list(root.iterdir())
    if len(children) != 1 or not children[0].is_dir():
        raise ValueError(tr("GitHub 원본 압축 형식이 아닙니다.", "Unexpected GitHub archive format."))
    return children[0]


def snapshot(src, dest):
    total = count = 0
    for folder, dirs, files in os.walk(src, onerror=lambda e: fail(e)):
        here = Path(folder)
        dirs[:] = [d for d in dirs if allowed([d])]
        for name in dirs + files:
            if not allowed([name]):
                continue
            path = here / name
            info = path.lstat()
            if stat.S_ISLNK(info.st_mode) or getattr(info, "st_file_attributes", 0) & 1024:
                raise ValueError(tr("링크가 포함된 폴더는 지원하지 않습니다.", "Folders with links are unsupported."))
            if stat.S_ISDIR(info.st_mode):
                continue
            if not stat.S_ISREG(info.st_mode):
                raise ValueError(tr("일반 파일만 지원합니다.", "Only regular files are supported."))
            total += info.st_size
            count += 1
            if total > LIMIT or count > 3000:
                raise ValueError(tr("폴더 한도 초과 (3,000개, 48 MiB)", "Folder exceeds 3,000 entries or 48 MiB."))
            out = dest / path.relative_to(src)
            out.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(path, out)


def fail(error):
    raise error


@dataclass
class Plan:
    work: Path
    root: Path
    origin_pair: tuple
    entries: list
    packages: list
    reason_pair: tuple

    @property
    def origin(self):
        return tr(*self.origin_pair)

    @property
    def reason(self):
        return tr(*self.reason_pair)

    def summary(self):
        return "\n".join([self.origin, tr("감지한 파일   ", "Setup files   ") + (", ".join(inspect(self.root)) or tr("없음", "None")),
            tr("실행 후보   ", "Entry points   ") + (", ".join(self.entries) or tr("없음", "None")),
            tr("설치 패키지   ", "Packages   ") + (", ".join(self.packages) or tr("없음", "None")),
            self.reason or tr("실행 순서   가상환경 생성 → 패키지 준비 → 선택한 파일 실행", "Steps   Create environment → Prepare packages → Run script"),
            tr("작업 사본   ", "Working copy   ") + str(self.root)])


def prepare(source, base=BASE, demo=False):
    source = source.strip()
    if not demo and not source:
        raise ValueError(tr("주소나 폴더를 선택하세요.", "Enter a URL or select a folder."))
    remote = "://" in source
    if not demo and not remote:
        src = Path(source).expanduser().resolve(strict=True)
        if not src.is_dir() or base.resolve().is_relative_to(src):
            raise ValueError(tr("작업 저장 경로를 포함하지 않는 프로젝트 폴더를 선택하세요.", "Choose a project outside the working directory tree."))
    base.mkdir(parents=True, exist_ok=True)
    work = Path(tempfile.mkdtemp(prefix="run-", dir=base))
    root = work / "source"
    root.mkdir()
    try:
        if demo:
            origin = ("내장 데모 · 네트워크 연결 없음", "Built-in demo · Offline")
            (root / "main.py").write_text(demo_code(), encoding="utf8")
        elif remote:
            name = repository(source)
            api = "https://api.github.com/repos/" + name
            rev = json.loads(download(api + "/commits/HEAD"))["sha"]
            if not re.fullmatch("[0-9a-f]{40}", rev):
                raise ValueError(tr("커밋 확인 실패", "Commit verification failed."))
            root = unpack(download(api + "/zipball/" + rev), root)
            origin = (name + "  ·  " + rev[:12],) * 2
        else:
            snapshot(src, root)
            origin = ("로컬 프로젝트 · " + src.name, "Local project · " + src.name)
        entries = [p for p in ENTRIES if (root / p).is_file()]
        packages, reason = [], ("", "")
        req = root / "requirements.txt"
        if req.is_file():
            if req.stat().st_size > 65536:
                raise ValueError(tr("requirements.txt가 너무 큽니다.", "requirements.txt is too large."))
            for n, line in enumerate(req.read_text(encoding="utf-8-sig").splitlines(), 1):
                line = line.partition("#")[0].strip()
                if not line:
                    continue
                if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_.-]*(?:\s*(?:==|>=|<=|~=|>|<)\s*[A-Za-z0-9_.+*-]+)?", line):
                    reason = (f"분석 전용 · requirements.txt {n}행을 자동 설치할 수 없습니다.", f"Inspect only · Unsupported requirement on line {n}.")
                    break
                packages.append(line)
        elif set(inspect(root)) & {"pyproject.toml", "Pipfile", "setup.py", "environment.yml"}:
            reason = ("분석 전용 · 이 패키지 형식은 아직 설치할 수 없습니다.", "Inspect only · Unsupported package format.")
        if not entries:
            reason = ("분석 전용 · 최상위 폴더에 main.py, app.py 또는 run.py가 필요합니다.", "Inspect only · A top-level main.py, app.py or run.py is required.")
        return Plan(work, root, origin, entries, packages, reason)
    except Exception:
        shutil.rmtree(work, ignore_errors=True)
        raise


def execute(plan, entry, run):
    if plan.reason or entry not in plan.entries or entry not in ENTRIES:
        raise ValueError(tr("지원하는 실행 파일을 선택하세요.", "Select a supported entry point."))
    env = Path(tempfile.mkdtemp(prefix="env-", dir=plan.work))
    py = str(env / ("Scripts/python.exe" if os.name == "nt" else "bin/python"))
    exe = Path(sys.executable)
    if exe.name.lower() == "pythonw.exe":
        exe = exe.with_name("python.exe")
    run(tr("가상환경 생성", "Create virtual environment"), [str(exe), "-I", "-m", "venv", str(env)], plan.work)
    if plan.packages:
        run(tr("패키지 설치", "Install packages"), [py, "-I", "-m", "pip", "--isolated", "--disable-pip-version-check",
            "install", "--no-input", "--only-binary=:all:", *plan.packages], plan.work)
    run(tr("실행", "Run"), [py, "-E", "-X", "utf8", "-u", entry], plan.root)


def gui():
    import tkinter as tk
    from tkinter import ttk, filedialog, messagebox
    root = tk.Tk()
    root.title("Just Run   /   0.5")
    root.geometry("820x690")
    root.minsize(710, 630)
    bg, dark, muted, blue = "#f2f5fa", "#152239", "#50617a", "#214deb"
    font = "Malgun Gothic" if os.name == "nt" else "sans"
    root.configure(bg=bg)
    root.option_add("*Font", (font, 10))
    translated = []
    def row():
        f = tk.Frame(root, bg=bg)
        f.pack(fill="x", padx=28, pady=5)
        return f
    def label(f, s, size=10, color=dark):
        w = tk.Label(f, text=tr(*s) if isinstance(s, tuple) else s, bg=bg, fg=color, font=(font, size, "bold"), anchor="w")
        w.pack(side="left")
        if isinstance(s, tuple):
            translated.append((w, s))
        return w
    def button(f, title, command, main=False):
        b = tk.Button(f, text=tr(*title), command=command, bg=blue if main else "white",
                      fg="white" if main else dark, relief="flat", padx=14, pady=7, cursor="hand2")
        b.pack(side="left", padx=3)
        translated.append((b, title))
        return b
    header = row()
    label(header, "▶  Just Run", 22, blue)
    label(header, ("     Python 프로젝트 실행기", "     Python launcher"), 11, muted)
    label(row(), ("01    공개 GitHub 주소 또는 내 PC의 프로젝트 폴더", "01    Public GitHub URL or local project folder"))
    source = tk.StringVar()
    bar = row()
    field = tk.Entry(bar, textvariable=source, relief="flat", width=25)
    field.pack(side="left", expand=True, fill="x", ipady=9)
    def browse():
        folder = filedialog.askdirectory()
        if folder:
            source.set(folder)
            analyze()
    folderbtn = button(bar, ("폴더 선택", "Choose folder"), browse)
    check = button(bar, ("분석", "Analyze"), lambda: analyze(), True)
    demo = button(bar, ("데모 체험", "Try demo"), lambda: analyze(True))
    label(row(), ("02    실행 전 확인", "02    Review before running"))
    info = tk.Text(row(), height=7, wrap="char", relief="flat", padx=12, pady=10, fg=dark)
    info.pack(fill="x")
    def show(msg):
        info.config(state="normal")
        info.delete("1.0", "end")
        info.insert("end", msg)
        info.config(state="disabled")
    intro_text = ("예시   https://github.com/owner/repository\n\n분석할 때는 프로젝트 코드를 실행하지 않습니다.\n처음이라면 ‘데모 체험’을 누르고 아래에서 실행해 보세요.",
                  "Example   https://github.com/owner/repository\n\nInspection does not execute the project.\nStart with Try demo, then Install and run.")
    intro = tr(*intro_text)
    show(intro)
    actions = row()
    entry = ttk.Combobox(actions, state="readonly", width=14)
    entry.pack(side="left", padx=(0,8))
    view = button(actions, ("사본 열기", "Open copy"), lambda: reveal(plan.root))
    start = button(actions, ("설치 및 실행", "Install and run"), lambda: launch(), True)
    stop = button(actions, ("중지", "Stop"), lambda: cancel())
    label(row(), ("신뢰하는 코드만 실행하세요. 가상환경은 PC 파일과 네트워크 접근을 차단하지 않습니다.", "Only run trusted code. Virtual environments do not restrict file or network access."), 9, "#953a21")
    status = label(row(), ("03    실행 기록", "03    Activity"), 11)
    log = tk.Text(root, bg=dark, fg="#c6f2e7", font=("Consolas", 10), height=5,
                  relief="flat", padx=12, pady=10, wrap="char", state="disabled")
    log.pack(fill="both", expand=True, padx=28, pady=(2,20))
    languages = ttk.Combobox(header, values=("한국어", "English"), width=10, state="readonly")
    languages.current(0 if LANG == "ko" else 1)
    languages.pack(side="right")
    plan = proc = None
    busy = False
    messages = queue.Queue(maxsize=300)
    cancelled = threading.Event()

    def reveal(path):
        if os.name == "nt":
            os.startfile(str(path))
        else:
            subprocess.Popen(["open" if sys.platform == "darwin" else "xdg-open", str(path)])

    def change_language(event):
        global LANG
        nonlocal intro
        if busy:
            return
        LANG = "ko" if languages.current() == 0 else "en"
        for widget, texts in translated:
            widget.config(text=tr(*texts))
        intro = tr(*intro_text)
        if plan:
            show(plan.summary())
            status.config(text=tr("03    검토", "03    Review"))
        else:
            show(intro)

    languages.bind("<<ComboboxSelected>>", change_language)

    def refresh():
        languages.config(state="disabled" if busy else "readonly")
        for w in (field, check, folderbtn, demo):
            w.config(state="disabled" if busy else "normal")
        view.config(state="normal" if plan and not busy else "disabled")
        start.config(state="normal" if plan and not plan.reason and not busy else "disabled")
        stop.config(state="normal" if busy and plan else "disabled")
        entry.config(state="disabled" if busy else "readonly")

    def reset(*args):
        nonlocal plan
        plan = None
        entry.set("")
        entry.config(values=())
        show(intro)
        refresh()
    source.trace_add("write", reset)

    def cancel():
        cancelled.set()
        if proc and proc.poll() is None:
            proc.terminate()

    def run(stage, args, cwd):
        nonlocal proc
        if cancelled.is_set():
            raise RuntimeError(tr("중지됨", "Stopped"))
        messages.put(("log", "→ " + stage + "\n"))
        proc = subprocess.Popen(args, cwd=cwd, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT, text=True, encoding="utf8", errors="replace",
                creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
        if cancelled.is_set():
            cancel()
        with proc.stdout as stream:
            for line in iter(lambda: stream.readline(2048), ""):
                messages.put(("log", line))
        code = proc.wait()
        if cancelled.is_set():
            raise RuntimeError(tr("중지됨", "Stopped"))
        if code:
            raise RuntimeError(tr(f"{stage} 실패 · 종료 코드 {code}", f"{stage} failed · exit code {code}"))

    def task(fn):
        nonlocal busy
        busy = True
        cancelled.clear()
        refresh()
        def work():
            try:
                messages.put(("done", fn()))
            except Exception as e:
                messages.put(("error", str(e)))
        threading.Thread(target=work, daemon=True).start()

    def analyze(is_demo=False):
        if busy:
            return
        if is_demo:
            source.set("")
        reset()
        url = source.get()
        show(tr("검사 중…", "Inspecting…"))
        status.config(text=tr("03    분석 중", "03    Inspecting"))
        task(lambda: prepare(url, demo=is_demo))

    def launch():
        file = entry.get()
        if not plan or busy or not file:
            return
        warning = tr(
            f"{plan.origin}\n{file}  ·  패키지 {len(plan.packages)}개\n\n"
            "코드와 의존성은 내 계정 권한으로 실행됩니다. 파일 수정과 네트워크 접근이 가능합니다.\n"
            "출처와 사본을 확인했으며 실행하시겠습니까?",
            f"{plan.origin}\n{file}  ·  {len(plan.packages)} package(s)\n\n"
            "The code and dependencies can modify files and access the network with your permissions.\n"
            "Have you reviewed the source and working copy? Run now?")
        if messagebox.askokcancel(tr("실행 확인", "Confirm run"), warning, default="cancel"):
            status.config(text=tr("03    실행 중", "03    Running"))
            task(lambda: execute(plan, file, run))

    def poll():
        nonlocal busy, plan
        for _ in range(60):
            try:
                kind, data = messages.get_nowait()
            except queue.Empty:
                break
            if kind != "log":
                busy = False
                if kind == "error":
                    if not plan:
                        show(data)
                    status.config(text=tr("03    작업 중단", "03    Stopped"))
                    data += "\n"
                elif data:
                    plan = data
                    entry.config(values=plan.entries)
                    entry.set(plan.entries[0] if plan.entries else "")
                    show(plan.summary())
                    status.config(text=tr("03    분석 완료", "03    Inspection complete"))
                    data = plan.origin + tr(" · 분석 완료\n", " · Inspection complete\n")
                else:
                    status.config(text=tr("03    실행 완료", "03    Finished"))
                    data = tr("✓ 정상 종료\n", "✓ Completed successfully\n")
                refresh()
            log.config(state="normal")
            log.insert("end", data)
            if int(log.index("end").split(".")[0]) > 600:
                log.delete("1.0", "101.0")
            log.see("end")
            log.config(state="disabled")
        root.after(60, poll)

    def close():
        if busy and not messagebox.askyesno(tr("종료", "Quit"), tr("진행 중인 작업을 중단하고 종료할까요?", "Stop the current task and quit?")):
            return
        cancel()
        root.destroy()
    root.protocol("WM_DELETE_WINDOW", close)
    field.bind("<Return>", lambda e: analyze())
    refresh()
    poll()
    field.focus_set()
    root.mainloop()


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("path", nargs="?")
    args = parser.parse_args()
    if args.path:
        print(json.dumps(inspect(args.path), ensure_ascii=False, indent=2))
    else:
        gui()
