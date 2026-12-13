"""Isolate tests in a throwaway home containing synthetic events only."""
import json, os, tempfile
from pathlib import Path
from datetime import datetime, timezone

_tmp = tempfile.TemporaryDirectory()
_base = Path(_tmp.name).resolve()
os.environ['HOME'] = str(_base)
sid = '00000000-0000-4000-8000-000000000001'
stamp = datetime.now(timezone.utc).replace(microsecond=0).isoformat()
agy = _base/'.gemini/antigravity/brain'/sid/'.system_generated/logs/transcript.jsonl'
codex = _base/'.codex/sessions'/(sid+'.jsonl')
for f in (agy,codex):
    f.parent.mkdir(parents=True, exist_ok=True)
agy.write_text(json.dumps(dict(type='USER_INPUT',step_index=0,created_at=stamp))+'\n'+
               json.dumps(dict(type='PLANNER_RESPONSE',step_index=1,created_at=stamp,model='sample-A',
                               input_tokens=40,cache_read_tokens=80,output_tokens=20))+'\n')
codex.write_text(json.dumps(dict(type='event_msg',timestamp=stamp,payload=dict(type='token_count',
    info=dict(total_token_usage=dict(input_tokens=50,cached_input_tokens=30,output_tokens=10)),
    rate_limits=dict(limit_id='codex',primary=dict(used_percent=25,window_minutes=10080)))))+'\n')

agy_config=_base/'Library/Application Support/Antigravity/app_storage.json'
agy_config.parent.mkdir(parents=True,exist_ok=True)
codex_config=_base/'.codex/.codex-global-state.json'
def switch(alias):
    agy_config.write_text(json.dumps({'agy.onboarding.lastLoginUsername':alias+'@local'}))
    codex_config.write_text(json.dumps({'electron-renderer-content-owner':alias*64}))
switch('a')
