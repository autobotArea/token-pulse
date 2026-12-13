import Cocoa

enum Host:String, CaseIterable {
    case agy = "AGY", codex = "Codex"
    var bundle:String { self == .agy ? "com.google.antigravity" : "com.openai.codex" }
    // The Codex reference card spans [1203.5,1504.5] pt at 2x.
    // Keep the NSPanel integral and inset the WebKit card 0.5 pt on each side.
    var initial:CGSize { self == .agy ? CGSize(width:220,height:380) : CGSize(width:302,height:440) }
    var inset:CGPoint { self == .agy ? CGPoint(x:18,y:50) : CGPoint(x:7,y:270) }
}
struct WindowEntry {
    let pid:pid_t
    let id:Int
    let bounds:CGRect
    static func visible() -> [WindowEntry] {
        let raw = CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],kCGNullWindowID) as? [[String:Any]] ?? []
        let top=NSScreen.screens.first?.frame.maxY ?? 0
        return raw.compactMap { d in
            guard (d[kCGWindowLayer as String] as? Int)==0,
                  let pid=d[kCGWindowOwnerPID as String] as? Int,
                  let id=d[kCGWindowNumber as String] as? Int,
                  let rect=d[kCGWindowBounds as String] as? [String:Double],
                  let x=rect["X"],let y=rect["Y"],let w=rect["Width"],let h=rect["Height"],
                  (d[kCGWindowAlpha as String] as? CGFloat ?? 1)>0, w>2,h>2 else{return nil}
            return WindowEntry(pid:pid_t(pid),id:id,bounds:CGRect(x:x,y:top-y-h,width:w,height:h))
        }
    }
}
struct Geometry:Codable {
    var width:CGFloat, height:CGFloat, right:CGFloat, top:CGFloat
    // Older saves only contain top. Codex now measures from the bottom.
    var bottom:CGFloat?
    var folded=false
    init(_ h:Host){width=h.initial.width;height=h.initial.height;right=h.inset.x;top=h.inset.y}
    mutating func upgradeLegacyDefaults(_ host:Host) {
        let old: (CGFloat,CGFloat,CGFloat) = host == .agy ? (220,22,42):(300,10,288)
        guard width==old.0 && right==old.1 && top==old.2 else {return}
        width=host.initial.width;right=host.inset.x;top=host.inset.y
    }
    var bottomInset:CGFloat { max(6,bottom ?? 16) }
    func autoCollapse(in b:CGRect,host:Host)->Bool {
        let short = host == .codex ? b.height < height+bottomInset+360 : b.height < 560
        return b.width < (host == .agy ? 1400 : 1210) || short
    }
    func frame(in b:CGRect,host:Host, expand:Bool=false)->CGRect {
        // Use the host coordinate system, never absolute screen offsets.
        let narrow = autoCollapse(in:b,host:host)
        let tiny = b.width < 940 || b.height < 360
        let small = folded || (narrow && !expand)
        let chip = tiny && small
        let w = chip ? min(154,b.width-24) : min(width,small ? 222:380,b.width-24)
        let h:CGFloat = chip ? 34 : small ? 84 : min(height,b.height-64)
        let x = min(max(6,right),b.width-w-6)
        if host == .codex {
            let gap = min(bottomInset,b.height-h-36)
            return CGRect(x:round(b.maxX-w-x),y:round(b.minY+gap),width:w,height:h)
        }
        let y = min(max(36,top),b.height-h-12)
        return CGRect(x:round(b.maxX-w-x),y:round(b.maxY-h-y),width:w,height:h)
    }
}

struct Placement {
    let anchor:WindowEntry
    let frame:CGRect
    let needsOrder:Bool
    static func locate(host:Host,pids:Set<pid_t>,windows:[WindowEntry],widget:Int,otherWidgets:Set<Int>,geometry:Geometry,expand:Bool,sidePane:Bool=false) -> Placement? {
        guard let i=windows.firstIndex(where:{pids.contains($0.pid) && $0.bounds.width>=420 && $0.bounds.height>=220}) else{return nil}
        let anchor=windows[i]
        let frame:CGRect
        if host == .agy && sidePane {
            // Only use the toolbar. Leave full-screen and sidebar controls free.
            guard anchor.bounds.width>=1050 else{return nil}
            frame=CGRect(x:anchor.bounds.maxX-244,y:anchor.bounds.maxY-33,width:148,height:26)
        }else{
            frame=geometry.frame(in:anchor.bounds,host:host,expand:expand)
        }
        // Never draw over a foreground app, even when the host is partly visible.
        if windows[..<i].contains(where:{!otherWidgets.contains($0.id) && $0.bounds.intersects(frame)}){return nil}
        let above=windows[..<i].contains(where:{$0.id==widget})
        return Placement(anchor:anchor,frame:frame,needsOrder:!above)
    }
}

// Antigravity stores pane visibility per conversation, independently of the
// native window bounds. Decode only the flag, never tab inputs or file paths.
struct PaneState {
    private struct Storage:Decodable {
        let payload:String
        enum CodingKeys:String,CodingKey {case payload="aux-pane-session"}
    }
    private struct Session:Decodable {let conversationPanes:[String:Pane]}
    private struct Pane:Decodable {let isPaneOpen:Bool}
    private var flags:[String:Bool]=[:]
    private var lastKey:String?
    private(set) var open=false
    private(set) var override:Bool?
    var compact:Bool {override ?? open}
    mutating func toggle(){override = !compact}
    mutating func reset(){override=nil}
    mutating func load(_ data:Data) throws {
        let decoder=JSONDecoder()
        let text=try decoder.decode(Storage.self,from:data).payload
        let next=try decoder.decode(Session.self,from:Data(text.utf8)).conversationPanes.mapValues{$0.isPaneOpen}
        if next==flags{return}
        let changed=next.keys.filter{next[$0] != flags[$0]}
        // On launch only, prefer the last serialized entry as a hint. Once
        // running, a change to an older entry always wins over list order.
        if changed.count==1 {lastKey=changed.first}
        else if !changed.isEmpty || lastKey.flatMap({next[$0]})==nil {
            let candidates=changed.isEmpty ? Array(next.keys):Array(changed)
            lastKey=candidates.compactMap{key -> (String,String.Index)? in
                guard let index=text.range(of:"\""+key+"\"",options:.backwards)?.lowerBound else{return nil}
                return (key,index)
            }.max{$0.1<$1.1}?.0
        }
        flags=next
        open=lastKey.flatMap{flags[$0]} ?? false
        override=nil
    }
}
final class PaneReader {
    var state=PaneState()
    private let file:URL
    private var modified:Date?
    private var nextPoll:TimeInterval=0
    init(file:URL=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Antigravity/app_storage.json")){self.file=file}
    func poll(){
        let now=ProcessInfo.processInfo.systemUptime
        guard now>=nextPoll else{return}
        nextPoll=now+0.2
        guard let attrs=try? FileManager.default.attributesOfItem(atPath:file.path),
              attrs[.type] as? FileAttributeType == .typeRegular,
              let size=attrs[.size] as? Int, size<8_388_608,
              let date=attrs[.modificationDate] as? Date,date != modified,
              let data=try? Data(contentsOf:file) else{return}
        do {try state.load(data);modified=date}
        catch {nextPoll=now+1} // Retry partial writes without flashing the panel.
    }
}
