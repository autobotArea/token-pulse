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
