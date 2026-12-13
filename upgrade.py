"""Verified upgrade and one-version rollback for an existing local application."""
import os, sys, signal, subprocess, tempfile, time, uuid, shutil, plistlib
from pathlib import Path
from contextlib import ExitStack

def command(*args):
    subprocess.run(args,check=True)

def identity(app):
    command('codesign','--verify','--strict',app)
    meta=plistlib.loads((app/'Contents/Info.plist').read_bytes())
    if meta.get('CFBundleExecutable')!='TokenPulse' or meta.get('CFBundleName')!='Token Pulse':
        raise ValueError('Expected a Token Pulse application')
    return meta['CFBundleIdentifier'],meta['CFBundleShortVersionString']

def running(app):
    exe=str(app/'Contents/MacOS/TokenPulse')
    result=subprocess.check_output(['ps','-A','-o','pid=,comm='],text=True)
    return [int(p) for p,c in (line.strip().split(None,1) for line in result.splitlines() if len(line.split())>=2) if c==exe]

def stop(app):
    for pid in running(app):
        os.kill(pid,signal.SIGTERM)
    for _ in range(40):
        if not running(app):return
        time.sleep(.15)
    raise RuntimeError('Existing process still running')

def launch(app,verify):
    if not verify:
        command('open','-g',app)
        time.sleep(2)
        if not running(app):raise RuntimeError('Application did not launch')
        return
    ticket=str(uuid.uuid4()).upper()
    base=Path.home()/'Library/Application Support/Token Pulse'
    receipts=[base/('ready-'+ticket+'-'+name) for name in ['AGY','Codex']]
    try:
        command('open','-g',app,'--args','--verify-startup',ticket)
        for _ in range(100):
            time.sleep(.4)
            if all(p.exists() and p.read_bytes()==b'ready' for p in receipts) and running(app):
                print('PASS both live collectors and native WebKit views')
                return
        raise RuntimeError('Startup check timed out')
    finally:
        for p in receipts:p.unlink(missing_ok=True)

def replace(target,candidate,backup,verify):
    stop(target)
    target.rename(backup)
    try:
        candidate.rename(target)
        launch(target,verify)
    except BaseException:
        if target.exists():
            stop(target)
            target.rename(candidate)
        backup.rename(target)
        launch(target,False)
        raise

def main():
    if len(sys.argv)!=3 or sys.argv[1] not in ('install','rollback'):
        raise SystemExit('usage: python3 upgrade.py install|rollback "/path/to/Token Pulse.app"')
    target=Path(sys.argv[2]).expanduser().resolve(strict=True)
    if target.suffix!='.app':raise ValueError('Expected .app')
    oldID,oldVersion=identity(target)
    backups=Path.home()/'Library/Application Support/Token Pulse/Backups'
    backups.mkdir(parents=True,exist_ok=True,mode=0o700)
    if backups.stat().st_dev!=target.stat().st_dev:raise ValueError('Backup and application need the same volume')
    source=Path(__file__).resolve().parent
    install=sys.argv[1]=='install'
    with ExitStack() as stack:
        if install:
            command('bash',source/'qa.sh')
            stage=Path(stack.enter_context(tempfile.TemporaryDirectory(dir=backups)))
            candidate=stage/'candidate.bundle'
            command('bash',source/'build.sh',candidate)
            command('plutil','-replace','CFBundleIdentifier','-string',oldID,candidate/'Contents/Info.plist')
            command('codesign','-fs','-',candidate)
        else:
            copies=sorted(backups.glob('*/previous.bundle'),key=lambda p:p.parent.name,reverse=True)
            candidate=next((p for p in copies if identity(p)[0]==oldID),None)
            if not candidate:raise RuntimeError('No matching backup')
        newID,version=identity(candidate)
        if oldID!=newID:raise RuntimeError('Bundle ID mismatch')
        backup=backups/str(time.time_ns())/'previous.bundle'
        backup.parent.mkdir(mode=0o700)
        replace(target,candidate,backup,install)
        print('PASS',oldVersion,'->',version,'backup',backup.parent.name)

if __name__=='__main__':main()
