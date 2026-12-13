import Cocoa
import WebKit

let app=NSApplication.shared
let resources=Bundle.main.resourceURL!
#if PULSE_TEST
let prefs=UserDefaults(suiteName:"TokenPulseTests-"+UUID().uuidString)!
let base=URL(fileURLWithPath:ProcessInfo.processInfo.environment["HOME"]!).appendingPathComponent("Library/Application Support/Token Pulse")
#else
let prefs=UserDefaults.standard
let base=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Token Pulse")
#endif
let diagnostics=CommandLine.arguments.contains("--check-layout")
// A one-time, anonymous readiness receipt requested by the local installer.
let startupID:UUID? = {
    let args=CommandLine.arguments
    guard let i=args.firstIndex(of:"--verify-startup"),args.indices.contains(i+1) else{return nil}
    return UUID(uuidString:args[i+1])
}()
func trace(_ value:String){if diagnostics {print(value);fflush(stdout)}}

class Panel:NSPanel {
    var didAdjust:((Bool)->Void)?
    var dragging=false
    override var canBecomeKey:Bool { false }
    override func sendEvent(_ event:NSEvent){
        let point=event.locationInWindow
        if event.type == .leftMouseDown && point.y>frame.height-32 && point.x<frame.width-58 && point.y<frame.height-4 && frame.height>40 {
            dragging=true
            performDrag(with:event)
            dragging=false
            didAdjust?(false)
            return
        }
        super.sendEvent(event)
    }
}
class PulseWeb:WKWebView {
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool {true}
    override func willOpenMenu(_ menu:NSMenu,with event:NSEvent){menu.removeAllItems()}
}
class Widget:NSObject,WKScriptMessageHandler,WKNavigationDelegate,NSWindowDelegate {
    let host:Host
    var name:String {host.rawValue}
    var store:URL {base.appendingPathComponent(name+".json")}
    var key:String {"dock21."+name}
    var paneReader:PaneReader?
    var paneMenu:NSMenuItem?
    var geometry:Geometry
    var anchor:CGRect?
    var expand=false, resizing=false
    var lastStatus=""
    let panel=Panel(contentRect:NSRect(x:0,y:0,width:220,height:380),styleMask:[.borderless,.resizable,.nonactivatingPanel],backing:.buffered,defer:false)
    let detail=NSWindow(contentRect:NSRect(x:0,y:0,width:1040,height:710),styleMask:[.titled,.closable,.resizable,.miniaturizable],backing:.buffered,defer:false)
    var views=[WKWebView](),ready=Set<Int>(),config=[String:Any]()
    let proc=Process(),input=Pipe(),output=Pipe()
    private var startedAt=Date.distantPast
    private var reportedReady=false
    private var configError=false
    private var lastCheck=0
    private var pageStatus="waiting"
    var busy=false,previous=Data(),lastSent=Date.distantPast
    var pids=Set<pid_t>()
    var pendingTab:Int?
    init(_ h:Host){
        host=h;geometry=Geometry(h)
        super.init()
        #if !PULSE_TEST
        if host == .agy {paneReader=PaneReader()}
        #endif
        if let d=prefs.data(forKey:key),let g=try? JSONDecoder().decode(Geometry.self,from:d){geometry=g}
        else if let d=prefs.data(forKey:"dock2."+name),var g=try? JSONDecoder().decode(Geometry.self,from:d){
            g.upgradeLegacyDefaults(h)
            geometry=g
            persist()
        }
        let source=FileManager.default.fileExists(atPath:store.path) ? store : base.appendingPathComponent("preferences.json")
        if FileManager.default.fileExists(atPath:source.path) {
            if let d=try? Data(contentsOf:source),let c=try? JSONSerialization.jsonObject(with:d) as? [String:Any],
               c["history"]==nil || c["history"] is [[String:Any]] {
                config=filtered(c)
            } else {configError=true}
        }
        panel.title="Token Pulse · "+name
        panel.level = .normal
        panel.isOpaque=false;panel.backgroundColor = .clear;panel.hasShadow=false;panel.hidesOnDeactivate=false
        panel.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.canJoinAllApplications,.ignoresCycle]
        panel.animationBehavior = .none;panel.isReleasedWhenClosed=false
        panel.delegate=self
        panel.didAdjust={[weak self] size in self?.adjust(size)}
        detail.title="Token Pulse  ·  "+name;detail.minSize=NSSize(width:790,height:550);detail.center()
        detail.isReleasedWhenClosed=false;detail.appearance=NSAppearance(named:.darkAqua)
        let html=try! String(contentsOf:resources.appendingPathComponent("ui.html"),encoding:.utf8)
        for (i,w) in [panel as NSWindow,detail].enumerated(){
            let c=WKWebViewConfiguration();c.websiteDataStore = .nonPersistent(); c.userContentController.add(self,name:"host")
            let v=PulseWeb(frame:w.contentView!.bounds,configuration:c);views.append(v);v.navigationDelegate=self
            v.setValue(false,forKey:"drawsBackground");v.autoresizingMask=[.width,.height];w.contentView=v
            v.loadHTMLString(html.replacingOccurrences(of:"/*MODE*/false",with:i==0 ? "true":"false").replacingOccurrences(of:"/*HOST*/''",with:"'"+name+"'"),baseURL:nil)
        }
        proc.executableURL=URL(fileURLWithPath:"/usr/bin/python3")
        proc.arguments=["-IB",resources.appendingPathComponent("collect.py").path,name]
        proc.standardInput=input;proc.standardOutput=output
        do{try proc.run()}catch{notifyError()}
        discover()
    }
    func filtered(_ c:[String:Any])->[String:Any] {
        c.filter{[name,"hide","threshold","disabled"].contains($0.key) || (host == .agy && ["history","autoQuota"].contains($0.key))}
    }
    func discover(){pids=Set(NSRunningApplication.runningApplications(withBundleIdentifier:host.bundle).filter{!$0.isHidden && !$0.isTerminated}.map{$0.processIdentifier})}
    func persist(){prefs.set(try? JSONEncoder().encode(geometry),forKey:key)}
    func adjust(_ size:Bool){
        guard let a=anchor else{return}
        let f=panel.frame
        geometry.right=max(6,a.maxX-f.maxX)
        if !size {geometry.bottom=max(6,f.minY-a.minY)}
        if size && f.height>120{geometry.width=f.width;geometry.height=f.height}
        persist()
    }
    func windowWillStartLiveResize(_ n:Notification){resizing=true}
    func windowDidEndLiveResize(_ n:Notification){resizing=false;adjust(true)}
    func track(_ windows:[WindowEntry],_ ids:Set<Int>){
        guard !resizing && !panel.dragging else{return}
        if !pids.isEmpty {paneReader?.poll()}
        let compact=paneReader?.state.compact ?? false
        let action=compact ? "AGY · 恢复完整挂件":"AGY · 收到工具栏"
        if let item=paneMenu,item.title != action {item.title=action}
        guard config["disabled"] as? Bool != true,
              let p=Placement.locate(host:host,pids:pids,windows:windows,widget:panel.windowNumber,otherWidgets:ids,geometry:geometry,expand:expand,sidePane:compact) else {
            if panel.isVisible {panel.orderOut(nil)}
            if lastStatus != "hidden"{trace(name+" hidden");lastStatus="hidden"}
            return
        }
        anchor=p.anchor.bounds
        let f=p.frame
        if !compact && !geometry.autoCollapse(in:p.anchor.bounds,host:host) {expand=false}
        if panel.frame != f {
            panel.minSize=NSSize(width:1,height:1);panel.maxSize=NSSize(width:400,height:650)
            panel.setFrame(f,display:true)
            if f.height<370 {panel.minSize=f.size;panel.maxSize=f.size}
            else {panel.minSize=NSSize(width:210,height:370);panel.maxSize=NSSize(width:min(380,p.anchor.bounds.width-24),height:min(640,p.anchor.bounds.height-64))}
        }
        if !panel.isVisible || p.needsOrder {panel.order(.above,relativeTo:p.anchor.id)}
        if diagnostics{
            let s="host=\(p.anchor.bounds) panel=\(panel.frame) above=\(!p.needsOrder) visible=\(panel.isVisible)"
            if lastStatus != s {trace(name+" "+s);lastStatus=s}
        }
    }
    @objc func togglePane(){paneReader?.state.toggle()}
    @objc func reset(){paneReader?.state.reset();geometry=Geometry(host);expand=false;persist();config["disabled"]=false;save(config)}
    @objc func details(){showDetails(0)}
    func showDetails(_ tab:Int){pendingTab=tab;app.activate(ignoringOtherApps:true);detail.makeKeyAndOrderFront(nil);send()}
    func stop(){input.fileHandleForWriting.closeFile();if proc.isRunning{proc.terminate()}}
    func webView(_ webView:WKWebView,decidePolicyFor navigationAction:WKNavigationAction,decisionHandler:@escaping(WKNavigationActionPolicy)->Void){decisionHandler(navigationAction.request.url?.absoluteString=="about:blank" ? .allow:.cancel)}
    func save(_ c:[String:Any]){
        guard !configError else{showError("配置无法读取，已保护原文件");return}
        do{
            let clean=filtered(c)
            try FileManager.default.createDirectory(at:base,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
            try JSONSerialization.data(withJSONObject:clean).write(to:store,options:.atomic)
            config=clean;send()
        }catch{for i in ready{views[i].evaluateJavaScript("alertLocal('设置未保存')")}}
    }
    func userContentController(_ uc:WKUserContentController,didReceive m:WKScriptMessage){
        guard let i=views.firstIndex(where:{$0===m.webView}),let msg=m.body as? [String:Any],let a=msg["a"] as? String else{return}
        switch a{
        case "ready": ready.insert(i);send();refresh()
        case "quit":app.terminate(nil)
        case "fold":
            geometry.folded=panel.frame.height>120;expand = !geometry.folded;persist()
        case "detail":showDetails(msg["tab"] as? Int ?? 0)
        case "save":
            if var c=msg["v"] as? [String:Any]{
                c["history"]=config["history"]
                save(c)
                refresh()
            }
        case "claim":
            if host == .agy,let row=msg["v"] as? [String:Any],let profile=activeProfile,
               row["profile"] as? String==profile {
                pendingManual=["claim":row,"profile":profile]
                refresh()
            } else {showError("账号已变更，请重新确认")}
        case "snapshot":if let row=msg["v"] as? [String:Any]{saveSnapshot(row)}
        case "authorize":
            guard host == .agy,config["autoQuota"] as? Bool==true else{return}
            _=AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String:true] as CFDictionary)
            refresh()
        case "reset":reset()
        case "refresh":forceSend=true;refresh()
        default:break
        }
    }
    func showError(_ message:String){
        for i in ready{views[i].evaluateJavaScript("alertLocal('\(message)')")}
    }
    func notifyError(){
        activeProfile=nil
        pendingManual=nil
        previous=Data(#"{"failed":true}"#.utf8)
        send()
    }
    func send(){
        var visible=config
        visible["checked"]=lastCheck
        visible["configError"]=configError
        visible["pageStatus"]=pageStatus
        if host == .agy {
            visible["permission"]=permission
            let history=config["history"] as? [[String:Any]] ?? []
            visible["history"]=history.filter{$0["profile"]==nil || $0["profile"] as? String==activeProfile}
        }
        guard !previous.isEmpty,let cfg=try? JSONSerialization.data(withJSONObject:visible) else{return}
        for i in ready where i==0 || detail.isVisible {
            var js="receive("+String(decoding:previous,as:UTF8.self)+","+String(decoding:cfg,as:UTF8.self)+");"
            if i==1,let tab=pendingTab{js+="go(\(tab));";pendingTab=nil}
            let receipt=(i==0 && !reportedReady && !configError) ? startupID:nil
            if receipt != nil {
                js+=";Boolean(D && !D.failed && D.platform===bound && C.checked>0 && document.querySelector('main button'))"
            } else if diagnostics{js+="[D.platform,S.length,document.querySelectorAll('header select').length,document.querySelectorAll('.rings svg').length]"}
            views[i].evaluateJavaScript(js){v,e in
                if e != nil {trace(self.name+" JS error")}
                else if let id=receipt,v as? Bool==true {
                    let file=base.appendingPathComponent("ready-"+id.uuidString+"-"+self.name)
                    do {
                        try FileManager.default.createDirectory(at:base,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
                        try Data("ready".utf8).write(to:file,options:.atomic)
                        self.reportedReady=true
                    } catch {trace("startup check failed")}
                }
                else if diagnostics {trace(self.name+" view \(i) \(v ?? 0)")}
            }
        }
    }
    private var pendingManual:[String:Any]?
    private var activeProfile:String?
    private var permission=false
    private var forceSend=false
    private struct ScanStatus:Decodable { let profile:String?;let platform:String }
    private func applyQuota(_ check:ScanStatus, _ sample:QuotaSample?, _ manual:[String:Any]?) {
        guard host == .agy else{return}
        let previousProfile=activeProfile
        activeProfile=check.profile
        guard let profile=activeProfile,profile==previousProfile else{
            if manual != nil {showError("账号已变更，未写入快照")}
            return
        }
        var history=config["history"] as? [[String:Any]] ?? []
        if let row=manual,row["profile"] as? String==profile {
            if let claim=row["claim"] as? [String:Any] {
                guard let migrated=QuotaHistory.claiming(claim,in:history,profile:profile,now:Int(Date().timeIntervalSince1970)) else{
                    showError("旧快照已变化或已过期，请重新核对")
                    return
                }
                history=migrated
            } else {history.append(row)}
        } else if config["autoQuota"] as? Bool==true,let reading=sample,
                  let row=reading.record(profile:profile,previous:history.last(where:{$0["profile"] as? String==profile})) {
            history.append(row)
        } else{return}
        var updated=config
        updated["history"]=history
        save(updated)
    }
    private func saveSnapshot(_ row:[String:Any]){
        guard host == .agy,let profile=activeProfile,profile==row["profile"] as? String,
              let values=row["v"] as? [Double],values.count==4,values.allSatisfy({(0...100).contains($0)}),
              let resets=row["reset"] as? [Any],resets.count==2 else{return}
        let now=Int(Date().timeIntervalSince1970)
        guard resets.allSatisfy({$0 is NSNull || ($0 as? Int ?? 0)>now}) else{return}
        pendingManual=["profile":profile,"t":now,"v":values,"reset":resets,"source":"manual"]
        refresh()
    }
    func refresh(){
        guard proc.isRunning else{notifyError();return}
        if busy {
            if Date().timeIntervalSince(startedAt)>30 {notifyError()}
            return
        }
        busy=true
        startedAt=Date()
        let manual=pendingManual
        pendingManual=nil
        let automatic=host == .agy && config["autoQuota"] as? Bool==true
        let trusted=automatic && AXIsProcessTrusted()
        if trusted != permission {permission=trusted;forceSend=true}
        let front=trusted ? NSWorkspace.shared.frontmostApplication:nil
        let probe=front?.bundleIdentifier==Host.agy.bundle ? front?.processIdentifier:nil
        DispatchQueue.global(qos:.utility).async{
            let sample=probe.flatMap{UsagePage.read(pid:$0)}
            try? self.input.fileHandleForWriting.write(contentsOf:Data((self.name+"\n").utf8))
            var d=Data()
            while d.last != 10{let b=self.output.fileHandleForReading.availableData;if b.isEmpty{break};d.append(b)}
            let result=d
            DispatchQueue.main.async{
                self.busy=false
                guard !result.isEmpty,let check=try? JSONDecoder().decode(ScanStatus.self,from:result),
                      check.platform==self.name else{self.notifyError();return}
                self.lastCheck=Int(Date().timeIntervalSince1970)
                let status=probe==nil ? "waiting":(sample==nil ? "unavailable":"read")
                let changed=self.previous != result || status != self.pageStatus
                self.pageStatus=status
                self.previous=result
                self.applyQuota(check,sample,manual)
                if changed || self.forceSend || Date().timeIntervalSince(self.lastSent)>25 {
                    self.send();self.lastSent=Date();self.forceSend=false
                }
                if self.pendingManual != nil {self.refresh()}
            }
        }
    }
}
class Client:NSObject,NSApplicationDelegate {
    var widgets=[Widget]()
    let status=NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
    var timer:Timer?
    func applicationDidFinishLaunching(_ notification:Notification){
        status.button?.image=NSImage(systemSymbolName:"waveform.path.ecg",accessibilityDescription:"Token Pulse")
        let menu=NSMenu()
        for host in Host.allCases{
            let w=Widget(host);widgets.append(w)
            for (s,a) in [("用量详情",#selector(Widget.details)),("恢复挂件位置",#selector(Widget.reset))]{
                menu.addItem(withTitle:host.rawValue+" · "+s,action:a,keyEquivalent:"").target=w
            }
            if host == .agy {
                let item=menu.addItem(withTitle:"AGY · 收到工具栏",action:#selector(Widget.togglePane),keyEquivalent:"")
                item.target=w;w.paneMenu=item
            }
            menu.addItem(.separator())
        }
        menu.addItem(withTitle:"退出 Token Pulse",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q").target=app
        status.menu=menu
        let nc=NSWorkspace.shared.notificationCenter
        for event in [NSWorkspace.didActivateApplicationNotification,NSWorkspace.activeSpaceDidChangeNotification,NSWorkspace.didLaunchApplicationNotification,NSWorkspace.didTerminateApplicationNotification,NSWorkspace.didHideApplicationNotification,NSWorkspace.didUnhideApplicationNotification]{
            nc.addObserver(self,selector:#selector(changed),name:event,object:nil)
        }
        Timer.scheduledTimer(withTimeInterval:4,repeats:true){_ in self.widgets.forEach{$0.refresh();$0.discover()}}
        changed()
    }
    @objc func changed(){widgets.forEach{$0.discover()};track()}
    func track(){
        timer?.invalidate()
        let windows=WindowEntry.visible(),ids=Set(widgets.map{$0.panel.windowNumber})
        for w in widgets{w.track(windows,ids)}
        let delay:TimeInterval=NSEvent.pressedMouseButtons & 1 != 0 ? 1.0/45 : (widgets.contains{$0.panel.isVisible} ? 0.16:0.42)
        let t=Timer(timeInterval:delay,repeats:false){[weak self] _ in self?.track()}
        RunLoop.main.add(t,forMode:.common);timer=t
    }
    func applicationWillTerminate(_ n:Notification){widgets.forEach{$0.stop()}}
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool{
        if !widgets.contains(where:{$0.panel.isVisible}){widgets.first?.details()}
        return true
    }
}
let client=Client()
app.delegate=client;app.setActivationPolicy(.accessory);app.run()
