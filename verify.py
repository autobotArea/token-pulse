import fixtures
from collect import scan,parse,root
import tempfile,json
from pathlib import Path
data=scan('AGY')
rows=[r for s in data['s'] for r in s['rows']]
assert not data['errors'] and len(rows)==1 and sum(rows[0][4:7])==140
assert all(len(s['rows'])==len({r[2] for r in s['rows']}) for s in data['s'])
counts=[sum(r[j] for r in rows) for j in range(4,7)]
print('AGY',len(data['s']),len(rows),counts,sum(counts))
assert scan('AGY')==data
with tempfile.TemporaryDirectory() as t:
 p=Path(t)/'a.jsonl'
 a=dict(step_index=1,created_at='2026-12-01T03:00:00Z',input_tokens=6,cache_read_tokens=80,output_tokens=4,content='NO_BODY',thinking='NO_BODY')
 p.write_text((json.dumps(a)+'\n')*2+'{')
 rs,bad,*_=parse(p,False)
 assert len(rs)==1 and sum(rs[0][4:7])==90 and bad==1 and 'NO_BODY' not in str(rs)
 def cod(n):
  return json.dumps(dict(type='event_msg',timestamp=a['created_at'],payload=dict(type='token_count',info=dict(total_token_usage=dict(input_tokens=40*n,cached_input_tokens=15*n,output_tokens=3*n)))))+'\n'
 p.write_text(cod(1)+cod(1)+cod(2))
 rs,bad,*_=parse(p,True)
 assert len(rs)==2 and sum(sum(r[4:7]) for r in rs)==86 and not bad
print('dedup, partial line, privacy, repeat scan, cumulative deltas PASS')
import subprocess,sys
for name,other in [('AGY','Codex'),('Codex','AGY')]:
    p=subprocess.run([sys.executable,'-IB',str(Path(__file__).with_name('collect.py')),name],input=other+'\n'+name+'\n',text=True,capture_output=True,check=True)
    wrong,right=map(json.loads,p.stdout.splitlines())
    assert wrong=={'failed':True} and right['platform']==name and not right['errors']
    assert sum(sum(x[4:7]) for s in right['s'] for x in s['rows']) == (140 if name=='AGY' else 60)
    print(name,len(right['s']),'isolated collector PASS')

from unittest.mock import patch
from datetime import datetime,timezone
from collect import current_limits
start=int(datetime.fromisoformat(fixtures.stamp).timestamp())
def event(t):
    return json.dumps(dict(type='event_msg',timestamp=datetime.fromtimestamp(t,timezone.utc).isoformat(),
        payload=dict(type='token_count',rate_limits=dict(limit_id='codex',
        primary=dict(used_percent=33,window_minutes=300,resets_at=t+10),
        secondary=dict(used_percent=66,window_minutes=10080,resets_at=t+20)))))+'\n'
def profiles():
    return [scan(key) for key in ('AGY','Codex')]
with patch('collect.time.time',return_value=start+30) as clock:
    first=profiles()
    with fixtures.codex.open('a') as f:f.write(event(start+31))
    clock.return_value=start+32
    assert scan('Codex')['q'][1][0]==33
    fixtures.switch('b')
    second=profiles()
    for a,b in zip(first,second):
        assert a['profile'] and b['profile'] and a['profile']!=b['profile']
        assert a['s']==b['s'] and b['q'] is None
    assert profiles()==second
    assert '@local' not in json.dumps(second) and 'b'*64 not in json.dumps(second)
    clock.return_value=start+34
    with fixtures.codex.open('a') as f:f.write(event(start+34))
    assert len(scan('Codex')['q'])==3
    clock.return_value=start+45
    assert scan('Codex')['q']==[start+34,[66,10080,start+54]]
    clock.return_value=start+55
    assert scan('Codex')['q'] is None
    fixtures.agy_config.write_text('{')
    fixtures.codex_config.write_text('{}')
    assert all(a['profile'] is None and a['q'] is None for a in profiles())
    fixtures.switch('a')
    assert [a['profile'] for a in profiles()]==[a['profile'] for a in first]
    assert scan('Codex')['q'] is None
    for p in (fixtures._base/'Library/Application Support/Token Pulse').glob('*-quota-state.json'):
        assert not p.stat().st_mode & 0o077 and '@local' not in p.read_text() and 'a'*64 not in p.read_text()
print('PASS account isolation, retained totals, cutoff, expiry, unreadable markers, anonymous state')
# Absence and inactivity are different states. Neither is a reason to reset totals.
for name,folder in [('AGY',fixtures._base/'.gemini/antigravity/brain'),('Codex',fixtures._base/'.codex/sessions')]:
    assert scan(name)['source']=='ready'
    moved=folder.with_name('test-hold')
    folder.rename(moved)
    assert scan(name)['source']=='missing'
    folder.mkdir()
    assert scan(name)['source']=='empty'
    folder.rmdir()
    moved.rename(folder)
    assert scan(name)['source']=='ready'
print('PASS local data source missing, empty, restored')

import upgrade
with tempfile.TemporaryDirectory() as directory:
    folder=Path(directory)
    target,candidate,backup=[folder/name for name in ('current','new','backup')]
    for app,label in [(target,'original'),(candidate,'update')]:
        app.mkdir()
        (app/'label').write_text(label)
    with patch.object(upgrade,'stop'),patch.object(upgrade,'launch',side_effect=[RuntimeError('simulated startup failure'),None]) as launch:
        try:upgrade.replace(target,candidate,backup,True)
        except RuntimeError as e:assert 'simulated' in str(e)
        else:raise AssertionError('Expected rollback')
        assert launch.call_count==2 and (target/'label').read_text()=='original'
    with patch.object(upgrade,'stop'),patch.object(upgrade,'launch'):
        upgrade.replace(target,candidate,backup,True)
        assert (target/'label').read_text()=='update'
        upgrade.replace(target,backup,candidate,False)
        assert (target/'label').read_text()=='original'
print('PASS simulated startup failure, rollback and explicit restore')
