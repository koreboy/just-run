"""Cross-build the x64 GUI launcher on Debian with GCC, LLVM 19 and GNU binutils."""
import ctypes as ct
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parent
OUT = ROOT / "JustRun-Win64.exe"


def run(*args):
    subprocess.run(args, check=True)


def header():
    stub = (ROOT / 'windows.stub').read_text()
    values = dict(re.findall('set "(JR_[A-Z]+)=(.*)"', stub))
    setup = next(line for line in stub.splitlines() if ' -NoProfile ' in line)
    args = {'RUNTIME_DIR': values['JR_HOME'].removeprefix('%JR_DIR%'),
            'RUNTIME_SHA': values['JR_SHA'],
            'RUNTIME_URL': values['JR_URL'].replace('%%', '%'),
            'SETUP_ARGS': setup.split('powershell.exe" ')[1]}
    assert args['RUNTIME_URL'].startswith('https://github.com/astral-sh/')
    assert len(args['SETUP_ARGS']) < 6000
    return ''.join(f'#define {key} L{json.dumps(val)}\n' for key, val in args.items())


def assemble(source, obj):
    lib = ct.CDLL('libLLVM.so.19.1')
    ptr, char, integer = ct.c_void_p, ct.c_char_p, ct.c_int
    def call(name, result=None, types=(), args=()):
        f = getattr(lib, 'LLVM'+name)
        f.argtypes, f.restype = types, result
        return f(*args)
    for part in ('TargetInfo','Target','TargetMC','AsmParser','AsmPrinter'):
        call('InitializeX86'+part)
    triple = b'x86_64-pc-windows-msvc'
    target, error = ptr(), char()
    if call('GetTargetFromTriple', integer, (char,ptr,ptr),
            (triple,ct.byref(target),ct.byref(error))):
        raise RuntimeError(error.value)
    machine = call('CreateTargetMachine',ptr,(ptr,char,char,char,integer,integer,integer),
                   (target,triple,b'generic',b'',2,0,0))
    mod = call('ModuleCreateWithName',ptr,(char,),(b'launcher',))
    call('SetTarget',None,(ptr,char),(mod,triple))
    call('SetModuleInlineAsm2',None,(ptr,char,ct.c_size_t),(mod,source,len(source)))
    if call('TargetMachineEmitToFile',integer,(ptr,ptr,char,integer,ptr),
            (machine,mod,obj.encode(),1,ct.byref(error))):
        raise RuntimeError(error.value)


def main():
    with tempfile.TemporaryDirectory() as temp:
        os.chdir(temp)
        Path('runtime.h').write_text(header())
        run('gcc','-I.', '-S','-Os','-mabi=ms','-fshort-wchar','-ffreestanding',
            '-mno-red-zone','-fno-asynchronous-unwind-tables','-fno-stack-protector',
            '-o','launcher.s', ROOT/'launcher.c')
        # Translate GNU ELF section directives to Windows COFF for LLVM's assembler.
        lines = []
        for line in Path('launcher.s').read_text().splitlines():
            s = line.strip()
            if s.startswith(('.file','.type','.size','.local','.ident','.section\t.note')):
                continue
            if s.startswith('.section\t.rodata'):
                line = '.section .rdata,"dr"'
            elif s.startswith('.comm'):
                sym, size, alignment = s.split()[1].split(',')
                line = f'.bss\n.balign {alignment}\n{sym}:\n.zero {size}\n.text'
            lines.append(line.replace('@PLT',''))
        assemble(('\n'.join(lines)+'\n').encode(), 'launcher.obj')
        functions = re.findall(r'^extern \w+ (\w+)\(', (ROOT/'launcher.c').read_text(), re.M)
        for dll in ('kernel32','user32'):
            names = [x for x in functions if (x=='MessageBoxW') == (dll=='user32')]
            # Build import libraries from exported API names, without an SDK.
            Path('imports.def').write_text('LIBRARY '+dll+'.dll\nEXPORTS\n'+'\n'.join(names)+'\n')
            assemble((''.join('.globl '+n+'\n'+n+': ret\n' for n in names)).encode(),'imports.obj')
            run('ld','-mi386pep','--dll','--out-implib',dll+'.a','-o',dll+'.dll','imports.def','imports.obj')
        run('ld','-mi386pep','-e','start','--subsystem','windows','--no-insert-timestamp',
            '--dynamicbase','--nxcompat','-s','-o',OUT,'launcher.obj','kernel32.a','user32.a')
        # CPython reads the executable as a zipapp, without extracting a script.
        with zipfile.ZipFile(OUT,'a') as archive:
            archive.writestr('__main__.py',(ROOT/'app.py').read_bytes())
        os.chdir(ROOT)


if __name__ == '__main__':
    main()
