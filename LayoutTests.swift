import Cocoa

@main struct LayoutTests {
    static func main() throws {
        let lines=["Gemini Models","Weekly Limit Remaining will fully refresh in 1 day, 4 hours. 28%",
                   "Five Hour Limit Remaining will fully refresh in 25 minutes. 71%",
                   "Claude and GPT models","Five Hour Limit Remaining 100%","Weekly Limit Remaining 0%"]
        let sample=QuotaSample.parse(lines,now:100)!
        precondition(QuotaSample.parse(lines.flatMap{$0.components(separatedBy:" ")},now:100)?.values==sample.values)
        precondition(sample.values==[71,28,100,0] && sample.expiry==[1600,100900,nil,nil])
        precondition(QuotaSample.parse(Array(lines.dropLast()),now:100)==nil)
        precondition(QuotaSample.parse(lines+[lines[1]],now:100)==nil)
        precondition(QuotaSample.parse(lines.map{$0.replacingOccurrences(of:"71%",with:"101%")},now:100)==nil)
        precondition(QuotaSample.parse(lines.map{$0.replacingOccurrences(of:"Remaining",with:"Used")},now:100)==nil)
        let snap=sample.record(profile:"one",previous:nil)!
        let roundTrip=try JSONSerialization.jsonObject(with:JSONSerialization.data(withJSONObject:snap)) as! [String:Any]
        precondition(sample.record(profile:"one",previous:roundTrip)==nil)
        precondition(sample.record(profile:"two",previous:roundTrip) != nil)
        print("PASS AGY usage labels, resets, invalid/partial pages, duplicate suppression and account isolation")
        let legacyQuota:QuotaHistory.Row=["t":500,"v":[22.0,18,55,4],"reset":[550,600]]
        var request=legacyQuota
        request["profile"]="first"
        let claimed=QuotaHistory.claiming(request,in:[legacyQuota],profile:"first",now:510)!
        precondition(claimed[0]["t"] as? Int==500 && claimed[0]["reset"] as? [Int]==[550,600])
        precondition(QuotaHistory.claiming(request,in:claimed,profile:"first",now:520)==nil)
        precondition(QuotaHistory.claiming(request,in:[legacyQuota],profile:"other",now:510)==nil)
        precondition(QuotaHistory.claiming(request,in:[legacyQuota,legacyQuota],profile:"first",now:510)==nil)
        precondition(QuotaHistory.claiming(request,in:[legacyQuota],profile:"first",now:605300)==nil)
        print("PASS migration keeps time, resets and rejects duplicates, wrong profiles and stale rows")
        let ag=Geometry(.agy),cx=Geometry(.codex)
        let ids:Set<Int>=[30,40]
        func entry(_ id:Int,_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat)->WindowEntry{
            WindowEntry(pid:pid_t(id),id:id,bounds:CGRect(x:x,y:y,width:w,height:h))
        }
        func place(_ h:Host,_ windows:[WindowEntry],_ g:Geometry?=nil,_ expand:Bool=false)->Placement?{
            Placement.locate(host:h,pids:h == .agy ? [1]:[2],windows:windows,widget:h == .agy ? 30:40,otherWidgets:ids,geometry:g ?? Geometry(h),expand:expand)
        }
        let full=entry(1,0,0,1512,949),other=entry(2,0,0,1512,949)
        precondition(place(.agy,[full])?.frame==CGRect(x:1274,y:16,width:220,height:380))
        precondition(place(.codex,[other])?.frame==CGRect(x:1203,y:16,width:302,height:440))
        let agFrame=place(.agy,[full])!.frame, codexFrame=place(.codex,[other])!.frame
        precondition(agFrame.minX-1264==10 && 1504-agFrame.maxX==10 && agFrame.minY==16 && 949-agFrame.maxY>=360)
        precondition(codexFrame.minX+0.5==1203.5 && codexFrame.maxX-0.5==1504.5 && codexFrame.minY==16 && 949-codexFrame.maxY==493)
        var legacy=ag;legacy.right=22;legacy.top=42;legacy.folded=true;legacy.upgradeLegacyDefaults(.agy)
        precondition(legacy.right==18 && legacy.top==50 && legacy.folded)
        var oldCodex=cx;oldCodex.width=300;oldCodex.right=10;oldCodex.top=288;oldCodex.upgradeLegacyDefaults(.codex)
        precondition(oldCodex.width==302 && oldCodex.right==7 && oldCodex.top==270)
        legacy.top=120;legacy.upgradeLegacyDefaults(.agy);precondition(legacy.top==120)
        let old=try JSONDecoder().decode(Geometry.self,from:Data(#"{"width":302,"height":440,"top":270,"right":7,"folded":false}"#.utf8))
        precondition(place(.codex,[other],old)?.frame==codexFrame)
        let previousAGY=try JSONDecoder().decode(Geometry.self,from:Data(#"{"width":220,"height":380,"top":50,"right":18,"folded":false}"#.utf8))
        precondition(place(.agy,[full],previousAGY)?.frame==agFrame)
        let shortAGY=entry(1,-1500,55,1440,755)
        let tallAGY=entry(1,-1500,55,1440,756)
        precondition(place(.agy,[shortAGY])!.frame.height==84)
        precondition(place(.agy,[tallAGY])!.frame.height==380)
        precondition(place(.agy,[shortAGY],nil,true)!.frame.minY==71)
        precondition(place(.agy,[entry(3,1190,650,320,250),full])?.frame==agFrame)
        print("PASS AGY bottom, legacy settings, short host and upper-right clearance")
        let short=entry(2,-1400,55,1340,815)
        let tall=entry(2,-1400,55,1340,816)
        precondition(place(.codex,[short])!.frame.height==84)
        precondition(place(.codex,[tall])!.frame.height==440)
        precondition(place(.codex,[short],nil,true)!.frame.height==440)
        var manual=cx;manual.bottom=30
        let restore=try JSONDecoder().decode(Geometry.self,from:JSONEncoder().encode(manual))
        precondition(place(.codex,[other],restore)?.frame.minY==30)
        func paneData(_ first:Bool,_ last:Bool) throws -> Data {
            let inner=#"{"conversationPanes":{"first":{"isPaneOpen":\#(first)},"last":{"isPaneOpen":\#(last)}}}"#
            return try JSONSerialization.data(withJSONObject:["aux-pane-session":inner])
        }
        var pane=PaneState()
        try pane.load(paneData(false,true));precondition(pane.compact)
        let toolbar=Placement.locate(host:.agy,pids:[1],windows:[full],widget:30,otherWidgets:ids,geometry:ag,expand:false,sidePane:pane.compact)!
        precondition(toolbar.frame.maxY==942 && toolbar.frame.minY==916 && toolbar.frame.maxX==1416)
        let unaffected=Placement.locate(host:.codex,pids:[2],windows:[other],widget:40,otherWidgets:ids,geometry:cx,expand:false,sidePane:true)!
        precondition(unaffected.frame==codexFrame)
        try pane.load(paneData(false,false));precondition(!pane.compact)
        try pane.load(paneData(true,false));precondition(pane.compact)
        do { try pane.load(Data("{".utf8));preconditionFailure() } catch {precondition(pane.compact)}
        pane.toggle();precondition(!pane.compact)
        try pane.load(paneData(true,false));precondition(!pane.compact)
        try pane.load(paneData(false,false));precondition(pane.override==nil && !pane.compact)
        precondition(place(.agy,[full])!.frame==agFrame)
        print("PASS pane on/off, partial writes, manual override, Codex isolation")
        let split=[entry(1,0,0,756,949),entry(2,756,0,756,949)]
        let a=place(.agy,split)!,c=place(.codex,split)!
        precondition(a.frame.height==34 && c.frame.height==34 && !c.frame.intersects(a.frame))
        precondition(place(.agy,split,nil,true)?.frame.height==380)
        precondition(place(.codex,split,nil,true)?.frame.height==440)
        precondition(place(.agy,[other,full])==nil && place(.codex,[other,full]) != nil)
        precondition(place(.codex,[full,other])==nil && place(.agy,[full,other]) != nil)
        precondition(place(.agy,[other])==nil && place(.codex,[])==nil)
        precondition(place(.agy,[entry(3,1350,100,200,300),full])==nil)
        precondition(place(.agy,[entry(3,0,0,900,900),full]) != nil)
        precondition(place(.agy,[entry(30,1274,16,220,380),full])?.needsOrder==false)
        precondition(place(.codex,[entry(2,0,0,90,40),other])?.anchor.bounds.width==1512)
        var custom=ag;custom.right=40;custom.bottom=30;custom.width=246;custom.height=410
        let saved=try JSONDecoder().decode(Geometry.self,from:JSONEncoder().encode(custom))
        let moved=entry(1,-1750,110,1512,949)
        precondition(place(.agy,[moved],saved)?.frame==CGRect(x:-524,y:140,width:246,height:410))
        precondition(place(.codex,[other],cx)?.frame.width==302)
        custom.folded=true
        precondition(place(.agy,[full],custom)?.frame.height==84)
        var count=0
        for h in Host.allCases {
            for width in [420,650,939,940,1209,1210,1399,1400,1512,2050] {
                for height in [220,320,379,489,560,850,949,1260] {
                    for x in [-1520,0,400] {
                        let b=entry(h == .agy ? 1:2,CGFloat(x),110,CGFloat(width),CGFloat(height))
                        for expand in [false,true] {
                            let f=place(h,[b],nil,expand)!.frame
                            precondition(b.bounds.contains(f))
                            precondition(f.minY-b.bounds.minY == 16)
                            count+=1
                        }
                    }
                }
            }
        }
        print("PASS split, move, fold, restore, occlusion, absence, multiple displays, persistence, \(count) frame checks")
    }
}
