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
let left=Widget(.agy),right=Widget(.codex)
left.paneReader=nil
left.pids=[10001];right.pids=[10002]
left.geometry=Geometry(.agy);right.geometry=Geometry(.codex)
left.config=[:];right.config=[:]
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
left.stop();right.stop()
