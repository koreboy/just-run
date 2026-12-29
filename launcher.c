// Just Run x64 GUI bootstrap. Build with build_exe.py, or MSVC /GS- /utf-8.
#include "runtime.h"
typedef unsigned short W;
typedef unsigned int U;
typedef void *H;
extern U GetUserDefaultUILanguage(void);
extern U GetModuleFileNameW(H,W*,U);
extern U GetEnvironmentVariableW(const W*,W*,U);
extern int SetEnvironmentVariableW(const W*,const W*);
extern U GetFileAttributesW(const W*);
extern U GetSystemDirectoryW(W*,U);
extern int MessageBoxW(H,const W*,const W*,U);
extern void ExitProcess(U);
extern int CreateProcessW(const W*,W*,H,H,int,U,H,const W*,H,H);
extern U WaitForSingleObject(H,U);
extern int GetExitCodeProcess(H,U*);
extern int CloseHandle(H);

static W home[2048], base[2048], python[2048], systemdir[2048], shell[2048];
static W line[32768], self[8192];
static U startup[26];
static struct {H process,thread; U pid,tid;} child;
static const W title[]=L"Just Run 0.5 · Preview";

static void fail(const W *s) {
    MessageBoxW(0,s,title,16);
    ExitProcess(1);
}
static void add(W *s,const W *t) {
    while (*s) ++s;
    while ((*s++=*t++)) {}
}
static int run(const W *exe, const W *args, U flags) {
    U result=1;
    line[0]=0;
    add(line,L"\""); add(line,exe); add(line,L"\" "); add(line,args);
    startup[0]=104;
    if (!CreateProcessW(exe,line,0,0,0,flags,0,systemdir,startup,&child)) return 0;
    CloseHandle(child.thread);
    if (WaitForSingleObject(child.process,0xffffffff)==0)
        GetExitCodeProcess(child.process,&result);
    CloseHandle(child.process);
    return result==0;
}
static W arguments[8400];
void start(void) {
    int ko=(GetUserDefaultUILanguage() & 1023)==18;
    U n=GetModuleFileNameW(0,self,8192);
    if (!n || n>=8192) fail(ko ? L"실행 파일 경로를 확인하세요." : L"Check the launcher path.");
    n=GetSystemDirectoryW(systemdir,1800);
    if (!n || n>=1800) fail(ko ? L"Windows 시스템 폴더를 찾을 수 없습니다." : L"Windows system directory not found.");
    n=GetEnvironmentVariableW(L"LOCALAPPDATA",base,1800);
    if (!n || n>=1800) fail(ko ? L"사용자 폴더를 찾을 수 없습니다." : L"Local user directory not found.");
    add(base,L"\\JustRun");
    add(home,base); add(home,RUNTIME_DIR);
    add(python,home); add(python,L"\\python\\python.exe");
    if (GetFileAttributesW(python)==0xffffffff) {
        if (MessageBoxW(0,ko ? L"최초 실행을 위해 Astral의 전용 Python 3.13을 GitHub에서 내려받을까요?\n\n약 46 MB · 사용자 폴더에 저장 · 시스템 PATH 유지\n다운로드 후 SHA-256을 확인합니다." : L"Download portable Python 3.13 from Astral on GitHub?\n\nAbout 46 MB in your user folder. System PATH unchanged.\nThe download will be checked against SHA-256.",title,0x124)!=6)
            ExitProcess(0);
        if (!SetEnvironmentVariableW(L"JR_DIR",base) ||
            !SetEnvironmentVariableW(L"JR_HOME",home) ||
            !SetEnvironmentVariableW(L"JR_SHA",RUNTIME_SHA) ||
            !SetEnvironmentVariableW(L"JR_URL",RUNTIME_URL)) fail(ko ? L"다운로드 설정 오류" : L"Download settings error.");
        add(shell,systemdir);
        add(shell,L"\\WindowsPowerShell\\v1.0\\powershell.exe");
        if (!run(shell,SETUP_ARGS,0) || GetFileAttributesW(python)==0xffffffff)
            fail(ko ? L"전용 Python 준비 실패. GitHub 연결과 Windows PowerShell, tar.exe 사용 가능 여부를 확인하세요." : L"Setup failed. Check GitHub access, Windows PowerShell and tar.exe.");
    }
    add(arguments,L"-I -X utf8 \""); add(arguments,self); add(arguments,L"\"");
    if (!run(python,arguments,0x08000000))
        fail(ko ? L"프로그램이 정상적으로 종료되지 않았습니다. 사용자 폴더의 JustRun 런타임과 실행 환경을 확인하세요." : L"Just Run stopped unexpectedly. Check the runtime in your local user folder.");
    ExitProcess(0);
}
