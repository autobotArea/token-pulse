"""Offline check of a source tree. Never print matching content."""
import re
import sys
from pathlib import Path

root = Path(sys.argv[1] if len(sys.argv)>1 else '.')
rules = {
    'personal path': r'/(?:Users|home)/[^/\s]+/',
    'mail': r'[\w.+-]+@[\w.-]+\.[a-z]{2,}',
    'address': r'\b(?:\d{1,3}\.){3}\d{1,3}\b',
    'credential': r'(?:github_pat_|gh[pousr]_|sk-|AIza)[\w-]{14,}|-----BEGIN [A-Z ]*PRIVATE KEY|(?:password|token|secret|authorization|cookie|api_key)\s*[:=]\s*["\x27][^"\x27]{5,}|bearer\s+[a-z0-9_.-]{10,}',
    'session id': r'\b(?!0{8}-0000-4000-8000-0{11}1)[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}\b',
}
failed=False
count=0
for f in sorted(root.iterdir()):
    if f.name in {'.git','build','__pycache__','.DS_Store'} and not f.is_symlink():continue
    if f.is_symlink() or not f.is_file() or (f.name not in {'.gitignore','pre-push','Info.plist'} and f.suffix not in {'.swift','.md','.sh','.py','.html'}):
        print('Unexpected publication entry',f.name)
        failed=True
        continue
    text=f.read_text()
    count+=1
    for name,pattern in rules.items():
        if re.search(pattern,text,re.I):
            print('Check',f.name,name)
            failed=True
print('Source privacy check:',count,'files')
if failed or not count:sys.exit(1)
