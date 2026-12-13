import Cocoa
import ApplicationServices

struct QuotaSample {
    let values:[Double]
    let expiry:[Int?]
    let time:Int

    // Match labels, never tab order, percentages in explanatory text or "used".
    static func parse(_ lines:[String], now:Int) -> QuotaSample? {
        var group:Int?, values=[Int:Double](), ends=[Int:Int]()
        let percent=try! NSRegularExpression(pattern:#"(?<![\d.+-])(\d{1,3}(?:\.\d+)?)\s*%"#)
        let duration=try! NSRegularExpression(pattern:#"(\d+)\s+(day|hour|minute|second)s?\b"#)
        // Chromium may expose a row as one AXGroup or several adjacent text nodes.
        let normalized=lines.joined(separator:" ").lowercased().split(whereSeparator:{$0.isWhitespace}).joined(separator:" ")
        let parts=["gemini models","claude and gpt models","weekly limit remaining","five hour limit remaining"]
            .reduce(normalized){ $0.replacingOccurrences(of:$1,with:"\n"+$1) }
        for part in parts.split(separator:"\n") {
            let line=part.trimmingCharacters(in:.whitespaces)
            if line.hasPrefix("gemini models") {group=0;continue}
            if line.hasPrefix("claude and gpt models") {group=2;continue}
            guard let base=group else{continue}
            let index:Int
            if line.hasPrefix("weekly limit remaining "){index=base+1}
            else if line.hasPrefix("five hour limit remaining "){index=base}
            else{continue}
            let text=line as NSString, range=NSRange(location:0,length:text.length)
            let hits=percent.matches(in:line,range:range)
            guard hits.count==1,values[index]==nil,
                  let v=Double(text.substring(with:hits[0].range(at:1))),v<=100 else{return nil}
            values[index]=v
            if line.contains("refresh in ") {
                var seconds=0
                for hit in duration.matches(in:line,range:range) {
                    guard let n=Int(text.substring(with:hit.range(at:1))),n<=604800,
                          let scale=["day":86400,"hour":3600,"minute":60,"second":1][text.substring(with:hit.range(at:2))] else{return nil}
                    seconds+=n*scale
                }
                if seconds>0 {ends[index]=now+min(seconds,index%2==0 ? 18000:604800)}
            }
        }
        guard values.count==4 else{return nil}
        return QuotaSample(values:(0..<4).map{values[$0]!},expiry:(0..<4).map{ends[$0]},time:now)
    }

    func record(profile:String,previous:[String:Any]?) -> [String:Any]? {
        if let previous=previous,previous["profile"] as? String==profile,
           previous["source"] as? String=="page",previous["v"] as? [Double]==values,
           let t=previous["t"] as? Int,time>=t,time-t<900,
           let old=previous["expiry"] as? [Any],old.count==4,
           !old.contains(where:{($0 as? Int ?? Int.max)<=time}) {return nil}
        let times:[Any]=expiry.map{value in if let value=value{return value};return NSNull()}
        return ["profile":profile,"t":time,"v":values,"expiry":times,"reset":[times[1],times[3]],"source":"page"]
    }
}

// Opt-in, read-only. Limit traversal to the frontmost AGY window's settings
// dialog. Never walk the chat tree, editable fields, links or secure text.
enum UsagePage {
    private static func attr(_ e:AXUIElement,_ name:String)->CFTypeRef? {
        var out:CFTypeRef?
        guard AXUIElementCopyAttributeValue(e,name as CFString,&out) == .success else{return nil}
        return out
    }
    private static func children(_ e:AXUIElement)->[AXUIElement] {
        attr(e,"AXChildren") as? [AXUIElement] ?? []
    }
    private static func role(_ e:AXUIElement)->String {attr(e,"AXRole") as? String ?? ""}
    private static func label(_ e:AXUIElement)->String {
        for k in ["AXTitle","AXDescription"] {
            if let text=attr(e,k) as? String,!text.isEmpty{return text}
        }
        return ""
    }
    private static func rect(_ e:AXUIElement)->CGRect? {
        guard let p=attr(e,"AXPosition"),let s=attr(e,"AXSize"),
              CFGetTypeID(p)==AXValueGetTypeID(),CFGetTypeID(s)==AXValueGetTypeID() else{return nil}
        var origin=CGPoint.zero,size=CGSize.zero
        guard AXValueGetValue(p as! AXValue,.cgPoint,&origin),
              AXValueGetValue(s as! AXValue,.cgSize,&size) else{return nil}
        return CGRect(origin:origin,size:size)
    }
    private static func text(_ e:AXUIElement,_ depth:Int=0)->String {
        guard depth<5 else{return ""}
        switch role(e){
        case "AXStaticText":return attr(e,"AXValue") as? String ?? label(e)
        case "AXHeading","AXGroup","AXGenericElement":
            let result=children(e).prefix(16).map{text($0,depth+1)}.filter{!$0.isEmpty}.joined(separator:" ")
            return result.isEmpty ? label(e):result
        default:return ""
        }
    }
    static func read(pid:pid_t) -> QuotaSample? {
        guard AXIsProcessTrusted(),let app=NSRunningApplication(processIdentifier:pid),
              app.bundleIdentifier==Host.agy.bundle,app.isActive else{return nil}
        let root=AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(root,0.2)
        guard let value=attr(root,"AXFocusedWindow"),CFGetTypeID(value)==AXUIElementGetTypeID() else{return nil}
        let window=value as! AXUIElement
        guard let bounds=rect(window),attr(window,"AXMinimized") as? Bool != true else{return nil}
        // Search only structural containers near the web root for Settings.
        var queue=[window],dialog:AXUIElement?
        for depth in 0..<6 {
            var next=[AXUIElement]()
            for node in queue.prefix(24) {
                for e in children(node).prefix(20) {
                    let kind=role(e)
                    guard ["AXGroup","AXWebArea","AXScrollArea","AXDialog","AXSheet"].contains(kind) else{continue}
                    if kind != "AXWebArea" {
                        let title=label(e)
                        if title=="Settings" {dialog=e;break}
                        if depth>=3 && !title.isEmpty {continue}
                    }
                    next.append(e)
                }
                if dialog != nil{break}
            }
            if dialog != nil{break}
            queue=next
        }
        guard let settings=dialog,let box=rect(settings)?.intersection(bounds),!box.isEmpty else{return nil}
        queue=[settings]
        for _ in 0..<6 {
            var next=[AXUIElement]()
            for node in queue.prefix(40) {
                let items=children(node)
                guard let start=items.firstIndex(where:{role($0)=="AXHeading" && text($0).hasPrefix("Models & Usage")})
                else {
                    next+=items.filter{["AXGroup","AXScrollArea","AXGenericElement"].contains(role($0))}
                    continue
                }
                var lines=[String](),active=false
                for e in items.dropFirst(start+1) {
                    if role(e)=="AXHeading" {
                        let title=text(e)
                        active=["Gemini Models","Claude and GPT models"].contains(title)
                        if active {lines.append(title)}
                    } else if active,let frame=rect(e),box.contains(CGPoint(x:frame.midX,y:frame.midY)) {
                        lines.append(text(e))
                    }
                }
                guard app.isActive,AXIsProcessTrusted(),let current=attr(root,"AXFocusedWindow"),
                      CFEqual(value,current),rect(settings)?.intersects(bounds)==true else{return nil}
                return QuotaSample.parse(lines,now:Int(Date().timeIntervalSince1970))
            }
            queue=next
        }
        return nil
    }
}

// Claim just the selected legacy row. Recheck its original data and the live
// profile after the next scan. Never change the sampling time or resets.
enum QuotaHistory {
    typealias Row = [String:Any]
    static func claiming(_ row:Row, in history:[Row], profile:String, now:Int) -> [Row]? {
        guard !profile.isEmpty, row["profile"] as? String == profile,
              let t=row["t"] as? Int, t>0, t<=now, now-t<604800,
              let v=row["v"] as? [Double],v.count==4,v.allSatisfy({(0...100).contains($0)}) else{return nil}
        let matches=history.indices.filter{history[$0]["t"] as? Int==t && history[$0]["v"] as? [Double]==v}
        guard matches.count==1,let i=matches.first,history[i]["profile"]==nil else{return nil}
        var updated=history
        updated[i]["profile"]=profile
        updated[i]["source"]="legacy"
        return updated
    }
}
