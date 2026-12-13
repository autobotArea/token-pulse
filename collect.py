"""Read only local telemetry. No transcript text leaves this process."""
from pathlib import Path
from datetime import datetime
from urllib.parse import unquote,urlparse
import sys,json,sqlite3,re
home=Path.home()
root=home/'.gemini/antigravity'
cache={}
def metadata():
    ans={}
    db=root/'conversation_summaries.db'
    try:
        con=sqlite3.connect(db.as_uri()+'?mode=ro&immutable=1',uri=True)
        for i,title,p,w,parent in con.execute('select conversation_id,title,project_id,workspace_uris,parent_conversation_id from conversation_summaries'):
            label=''
            try:label=Path(unquote(urlparse(json.loads(w)[0]).path)).name
            except Exception:pass
            ans[i]=[title[:65] or i[:8],label or ('项目 '+p[:6] if p else '未分组'),parent,p]
        con.close()
    except sqlite3.Error:pass
    return ans
def stamp(s):
    return int(datetime.fromisoformat(s.replace('Z','+00:00')).timestamp())
def parse(path,codex):
    rows=[]; seen=set(); turn=0; model=''; prev=[0]*3; bad=0; project=''; limits=None
    with open(path,'rb') as f:
        for line in f:
            if codex and not any(v in line for v in (b'"token_count"',b'"turn_context"',b'"session_meta"',b'"user_message"')):continue
            try:
                x=json.loads(line)
                if codex:
                    a=x.get('payload') or {}
                    if x['type']=='session_meta':project=Path(a.get('cwd','')).name;continue
                    if x['type']=='turn_context':model=a.get('model','');continue
                    if x['type']!='event_msg':continue
                    if a.get('type')=='user_message':turn+=1;continue
                    if a.get('type')!='token_count':continue
                    ts=stamp(x['timestamp'])
                    q=a.get('rate_limits') or {}
                    if q.get('limit_id')=='codex':
                        windows=[[z.get(k) for k in ('used_percent','window_minutes','resets_at')]
                                 for z in (q.get('primary'),q.get('secondary'))
                                 if z and isinstance(z.get('used_percent'),(float,int)) and z.get('window_minutes') in (300,10080)]
                        if windows:limits=[ts]+windows
                    t=(a.get('info') or {}).get('total_token_usage')
                    if not t:continue
                    cur=[t['input_tokens']-t.get('cached_input_tokens',0),t.get('cached_input_tokens',0),t['output_tokens']]
                    values=[a-b for a,b in zip(cur,prev)]
                    if min(values)<0:bad+=1;prev=cur;continue
                    prev=cur
                    if not sum(values):continue
                    step=len(rows)+1;tools=0
                else:
                    if x.get('type')=='USER_INPUT':turn+=1
                    if 'input_tokens' not in x:continue
                    step=x['step_index']
                    if step in seen:continue
                    seen.add(step)
                    ts=stamp(x['created_at']);model=x.get('model')
                    values=[int(x.get(k) or 0) for k in ('input_tokens','cache_read_tokens','output_tokens')]
                    tools=len(x.get('tool_calls') or [])
                rows.append([ts,turn,step,model or '未标注',*values,tools])
            except (ValueError,TypeError,KeyError,AttributeError,OverflowError):bad+=1
    return rows,bad,project,limits
def scan(platform):
    codex=platform=='Codex'
    md={} if codex else metadata()
    paths=(home/'.codex/sessions').rglob('*.jsonl') if codex else (root/'brain').glob('*/.system_generated/logs/transcript.jsonl')
    out=[]; errors=0; quota=None;live=set(); ids=set()
    for path in paths:
        i=path.stem[-36:] if codex else path.parents[2].name
        if not re.fullmatch('[0-9a-fA-F-]{36}',i) or i in ids:continue
        try:
            if path.resolve()!=path:continue
            st=path.stat(); sig=(st.st_size,st.st_mtime_ns)
            if path not in cache or cache[path][0]!=sig:cache[path]=(sig,parse(path,codex))
            live.add(path);ids.add(i)
            rows,bad,p,q=cache[path][1];errors+=bad
            if q and (not quota or q[0]>quota[0]):quota=q
            if not rows:continue
            title,project,parent,pid=md.get(i,[i[:8],p or '未分组','',''])
            out.append(dict(id=i,name=title,project=project,parent=parent,pid=pid,rows=rows))
        except OSError:errors+=1
    for path in list(cache):
        if path not in live:del cache[path]
    return dict(s=sorted(out,key=lambda a:a['rows'][-1][0],reverse=True),errors=errors,q=quota,platform=platform)
if __name__=='__main__':
    bound=sys.argv[1]
    assert bound in ('AGY','Codex')
    for line in sys.stdin:
        if line.strip()!=bound:
            print('{"failed":true}',flush=True)
            continue
        try:print(json.dumps(scan(bound),separators=(',',':')),flush=True)
        except Exception:print('{"failed":true}',flush=True)
