// Standalone test entry. Only creates test-owned windows, never changes other apps.
app.setActivationPolicy(.accessory)
func tick(_ seconds:Double){RunLoop.current.run(until:Date().addingTimeInterval(seconds))}
func testWindow(_ x:Int)->NSWindow{
    let w=NSWindow(contentRect:CGRect(x:x,y:110,width:540,height:470),styleMask:.borderless,backing:.buffered,defer:false)
    w.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.canJoinAllApplications]
    w.backgroundColor=NSColor(white:0.14,alpha:0.8)
    w.animationBehavior = .none;w.isReleasedWhenClosed=false
    let label=NSTextField(labelWithString:"Token Pulse · 双挂件验收")
    label.frame=CGRect(x:20,y:215,width:220,height:30)
    label.textColor = .white
    w.contentView?.addSubview(label)
    w.orderFrontRegardless()
    return w
}
let marker=base.deletingLastPathComponent().appendingPathComponent("Antigravity/app_storage.json")
try FileManager.default.createDirectory(at:marker.deletingLastPathComponent(),withIntermediateDirectories:true)
try FileManager.default.createDirectory(at:base,withIntermediateDirectories:true)
func account(_ alias:String){
    try! JSONSerialization.data(withJSONObject:["agy.onboarding.lastLoginUsername":alias+"@local"]).write(to:marker,options:.atomic)
}
account("first")
let savedAt=Int(Date().timeIntervalSince1970)-60
let legacyData=try JSONSerialization.data(withJSONObject:["history":[["t":savedAt,"v":[37,45,77,85],"reset":[NSNull(),NSNull()]]]])
let original=base.appendingPathComponent("preferences.json")
try legacyData.write(to:original)
func evaluate(_ w:Widget,_ js:String)->Bool {
    var ok=false,done=false
    w.views[0].evaluateJavaScript(js){v,_ in ok=(v as? Bool)==true;done=true}
    for _ in 0..<40 {if done{break};tick(0.05)}
    return ok
}
func eventually(_ w:Widget,_ js:String)->Bool {
    for _ in 0..<30 {
        if evaluate(w,js){return true}
        tick(0.1)
    }
    return false
}
let left=Widget(.agy),right=Widget(.codex)
left.paneReader=nil
left.pids=[10001];right.pids=[10002]
left.geometry=Geometry(.agy);right.geometry=Geometry(.codex)

tick(1.9)
let a=testWindow(40),b=testWindow(605)
let panels:Set<Int>=[left.panel.windowNumber,right.panel.windowNumber]
func cycle(){
    tick(0.2)
    let ids:Set<Int>=[a.windowNumber,b.windowNumber,left.panel.windowNumber,right.panel.windowNumber]
    let windows=WindowEntry.visible().filter{ids.contains($0.id)}.map{w in
        WindowEntry(pid:w.id==a.windowNumber ? 10001 : w.id==b.windowNumber ? 10002 : w.pid,id:w.id,bounds:w.bounds)
    }
    precondition(windows.allSatisfy{$0.bounds.width>0})
    left.track(windows,panels);right.track(windows,panels)
    tick(0.2)
}
func check(_ ok:Bool,_ label:String){
    print(ok ? "PASS":"FAIL",label);fflush(stdout)
    if !ok{exit(1)}
}
cycle()
let live=WindowEntry.visible().map{$0.id}
check(live.contains(left.panel.windowNumber) && live.contains(right.panel.windowNumber),"two visible NSPanel windows")
check(a.frame.contains(left.panel.frame) && b.frame.contains(right.panel.frame),"side by side")
check(left.panel.frame.height==34 && right.panel.frame.height==34,"automatic chips")
check((live.firstIndex(of:left.panel.windowNumber) ?? 1000)<(live.firstIndex(of:a.windowNumber) ?? -1) && (live.firstIndex(of:right.panel.windowNumber) ?? 1000)<(live.firstIndex(of:b.windowNumber) ?? -1),"relative window order")
print("window geometry",b.frame,right.panel.frame)
check(left.panel.frame.minY-a.frame.minY==16,"AGY folded bottom inset")
check(right.panel.frame.minY-b.frame.minY==16,"Codex folded bottom inset")
right.expand=true;cycle()
check(right.panel.frame.minY-b.frame.minY==16 && right.panel.frame.height>360,"Codex manual expansion")
b.setFrame(CGRect(x:605,y:86,width:540,height:505),display:true);cycle()
check(right.panel.frame.minY-b.frame.minY==16 && right.panel.frame.height==440,"Codex follows resized host bottom")
right.expand=false;cycle()
let f=left.panel.frame
a.setFrameOrigin(CGPoint(x:55,y:127));cycle()
check(left.panel.frame.origin.x==f.origin.x+15 && left.panel.frame.origin.y==f.origin.y+17,"move")
left.expand=true;cycle()
check(left.panel.frame.minY-a.frame.minY==16 && left.panel.frame.height==380,"AGY manual expansion")
a.setFrame(CGRect(x:55,y:100,width:540,height:510),display:true);cycle()
check(left.panel.frame.minY-a.frame.minY==16 && left.panel.frame.height==380,"AGY follows resized host bottom")
left.expand=false;cycle()
b.setFrame(a.frame,display:true);b.orderFrontRegardless();cycle()
check(!left.panel.isVisible && right.panel.isVisible,"occlusion")
b.orderOut(nil);cycle();cycle()
check(left.panel.isVisible && !right.panel.isVisible,"hide and restore")
left.paneReader=PaneReader(file:URL(fileURLWithPath:"/dev/null"))
left.togglePane();cycle()
check(!left.panel.isVisible,"no side panel overlap on narrow host")
a.setFrame(CGRect(x:40,y:127,width:1100,height:500),display:true);cycle()
check(left.panel.isVisible && left.panel.frame.height==26 && left.panel.frame.minY>a.frame.maxY-40,"toolbar only")
left.togglePane();cycle()
check(left.panel.frame.height==84 && left.panel.frame.minY-a.frame.minY==16,"restore without layout loss")
a.orderOut(nil);cycle();cycle()
check(!left.panel.isVisible && !right.panel.isVisible,"no orphan windows")
check(eventually(left,"!!D.profile && !C.autoQuota && !C.permission && balances().length===0 && quotaLabel().includes('确认归属')"),"old settings detected without granting permission")
check(evaluate(left,"window.before=D.profile;claimLegacy(0);true"),"native claim action")
check(eventually(left,"balances()[0]===37 && historyForProfile()[0].t===\(savedAt) && !legacyRows().length"),"claim preserves age")
check((try? Data(contentsOf:original))==legacyData,"original settings preserved")
account("second");left.refresh()
check(eventually(left,"D.profile && D.profile!==window.before && C.history.length===0 && !balances().length"),"no cross-account quota")
check(evaluate(left,"host('claim',{profile:window.before,t:\(savedAt),v:[37,45,77,85]});true"),"stale profile request")
tick(0.25)
check(evaluate(left,"balances().length===0"),"rejected cross-account claim")
check(evaluate(left,"host('snapshot',{profile:D.profile,v:[83,46,15,51],reset:[null,null]});true"),"manual update")
check(eventually(left,"balances()[0]===83 && historyForProfile().length===1"),"native manual bridge")
account("first");left.refresh()
check(eventually(left,"D.profile===window.before && balances()[0]===37 && C.history.length===1"),"switch back")
left.stop();right.stop()
let restarted=Widget(.agy)
check(eventually(restarted,"balances()[0]===37 && historyForProfile().length===1 && C.checked>0"),"restart, read stored snapshot")
restarted.stop();tick(0.4)
restarted.refresh()
check(eventually(restarted,"D.failed && balances().length===0"),"dead collector hides quota")
