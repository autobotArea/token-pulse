from playwright.sync_api import sync_playwright
import fixtures
from collect import scan
from pathlib import Path
from datetime import datetime
import json,time
root=Path(__file__).resolve().parent
d=scan('AGY')
print(len(d['s']),d['errors'],sum(sum(r[4:7]) for s in d['s'] for r in s['rows']))
c={'history':[{'profile':d['profile'],'t':int(time.time()),'v':[90,25,70,35]}]}
with sync_playwright() as p:
 b=p.chromium.launch(channel='chrome',headless=True)
 try:
  pg=b.new_page(device_scale_factor=2);pg.context.set_offline(True)
  failures=[]
  pg.on('pageerror',lambda e:failures.append(str(e)))
  pg.on('request',lambda r:failures.append(r.url))
  for mini in (True,False):
   pg.goto("about:blank")
   pg.set_viewport_size(dict(width=220 if mini else 1020,height=380 if mini else 710))
   pg.set_content((root/'ui.html').read_text().replace('/*MODE*/false',str(mini).lower()))
   pg.evaluate('([a,b])=>receive(a,b)',[d,c])
   if mini:
    print(pg.locator('main').inner_text()[:230],pg.evaluate('main.scrollHeight'))
    assert pg.locator('.rings svg').count()==4
    assert pg.evaluate('main.scrollHeight<=380')
    pg.screenshot(path=str(fixtures._base/'mini.png'));continue
   pg.screenshot(path=str(fixtures._base/'big.png'))
   for i in range(7):
    pg.locator('nav button').nth(i).click()
    print(i,pg.evaluate('document.body.scrollWidth'))
    if i==1:
     pg.locator('header select').last.select_option('all')
     assert pg.locator('tbody tr').count()==len(d['s'])
     pg.locator('tbody button').first.click()
     pg.locator('tbody tr').first.click()
     pg.locator('summary').first.click()
     assert pg.locator('details[open] tr').count()>1
    if i in (2,3):
     pg.locator('td button').first.click()
     assert pg.locator('tbody tr').count()>0
    if i==4:
     for j in range(4):pg.fill('#q'+str(j),str(j+25))
     pg.locator('form button').click()
     assert pg.locator('tbody tr').count()==2
     assert not pg.locator('#autoQuota').is_checked()
     pg.locator('#autoQuota').check()
     assert pg.get_by_text('申请辅助功能权限').count()==1
     pg.fill('#q0','19')
     pg.evaluate("()=>receive({...D,profile:'other'},C)")
     assert pg.locator('#q0').input_value()=='' and pg.evaluate('balances().length')==0
     assert pg.locator('tbody tr').count()==0 and pg.evaluate('S.length')==len(d['s'])
     pg.evaluate("p=>receive({...D,profile:p},C)",d['profile'])
     assert pg.evaluate('balances()')==[25,26,27,28]
     pg.evaluate("()=>{let q=C.history.at(-1);q.expiry=[now()-1,now()+120,now()-1,now()-1];render()}")
     assert pg.evaluate('balances()')==[None,26,None,None]
     pg.evaluate("()=>receive({...D,profile:null},{history:[{t:now(),v:[11,12,13,14]}]})")
     assert pg.locator('#snapshot').count()==0 and pg.locator('summary').count()==1
     assert pg.evaluate('balances().length')==0
     pg.evaluate("p=>receive({...D,profile:p},C)",d['profile'])
     assert pg.get_by_role('button',name='确认属于当前账号',exact=True).is_visible()
     assert pg.evaluate("balances().length===0 && quotaLabel().includes('确认归属')")
     pg.evaluate("window.webkit={messageHandlers:{host:{postMessage:m=>window.sent=m}}}")
     pg.get_by_role('button',name='确认属于当前账号',exact=True).click()
     assert pg.evaluate("sent.a==='claim' && sent.v.profile===D.profile && sent.v.t===C.history[0].t")
     pg.evaluate("()=>receive(D,{history:[{t:now()-604801,v:[1,1,1,1]}]})")
     assert not pg.get_by_role('button',name='确认属于当前账号',exact=True).count() and '已过期' in pg.evaluate("quotaLabel()")
     pg.evaluate("()=>receive({...D,source:'missing'},{autoQuota:true,permission:false})")
     assert '待授权' in pg.evaluate("quotaLabel()") and '不可读' in pg.locator('.statusline').inner_text()
     pg.evaluate("()=>receive({failed:true},C)")
     assert '采集异常' in pg.evaluate("quotaLabel()")
     pg.evaluate('([a,b])=>receive(a,b)',[d,c])
     assert not pg.evaluate("!!D.failed")
     print('quota page switch, form discard, permission, expiry, legacy PASS')
   cod=scan('Codex')
  for data,width,height in [(d,148,26),(d,220,380),(cod,302,440),(d,210,370),(cod,210,370),(d,154,34),(cod,154,34),(d,220,84),(cod,222,84),(cod,1020,710)]:
   pg.goto('about:blank')
   pg.set_viewport_size(dict(width=width,height=height))
   platform=data['platform']
   pg.set_content((root/'ui.html').read_text().replace('/*MODE*/false',str(width<400).lower()).replace("/*HOST*/''",repr(platform)))
   pg.evaluate('([a,b])=>receive(a,b)',[data,c if platform=='AGY' else {}])
   assert not pg.locator('header select').filter(has_text="Codex").count()
   assert pg.evaluate('D.platform')==platform
   if width<400:
    print(platform,width,height,pg.evaluate('[main.scrollHeight,main.scrollWidth]'))
    assert pg.evaluate('main.scrollHeight<=innerHeight&&main.scrollWidth<=innerWidth')
    if height==26:
     assert pg.locator('.toolbar').count()==1 and pg.locator('.rings').count()==0
     pg.evaluate("window.webkit={messageHandlers:{host:{postMessage:m=>window.sent=m}}}")
     pg.locator('.toolbar').click()
     assert pg.evaluate('sent.a')=='detail'
    if height>120:
     assert pg.locator('.rings svg').count()==(2 if platform=='Codex' else 4)
     if platform=='AGY':
      pg.evaluate("()=>receive(D,{history:[{profile:D.profile,v:[1,3,55,77],t:now()}]})")
      assert pg.locator('.rings+button.warn').count()==1
      pg.evaluate("()=>receive({...D,profile:'other'},C)")
      assert pg.locator('.rings+button.warn').count()==0
      pg.evaluate('([a,b])=>receive(a,b)',[data,c])
     if width in (220,302):
      box=pg.locator('main').bounding_box()
      print('card',platform,box)
      assert box['width']==(301 if platform=='Codex' else 220)
      if platform=='Codex': assert box['x']==box['y']==0.5
      pg.screenshot(path=str(fixtures._base/(platform+'.png')))
   else:
    for i in range(7):
     pg.locator('nav button').nth(i).click()
     if i==4:assert not pg.locator('form').count()
   pg.evaluate("platform=>receive({platform,s:[]},{})",'Codex' if platform=='AGY' else 'AGY')
   assert pg.evaluate('D.platform')==platform and pg.evaluate('S.length')==len(data['s'])
  print('errors',failures[:3]);assert not failures
 finally:b.close()
