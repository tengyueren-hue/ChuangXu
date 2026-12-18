import Cocoa

@_silgen_name("_AXUIElementGetWindow")
func windowNumber(_ el:AXUIElement,_ id:UnsafeMutablePointer<UInt32>)->AXError
typealias ID=UInt32
func get(_ el:AXUIElement,_ key:String)->AnyObject? {
    var v:CFTypeRef?
    AXUIElementCopyAttributeValue(el,key as CFString,&v)
    return v
}
func set(_ e:AXUIElement,_ key:String,_ v:CFTypeRef){
    AXUIElementSetAttributeValue(e,key as CFString,v)
}
func axRect(_ e:AXUIElement)->CGRect? {
    guard let p=get(e,"AXPosition"),let s=get(e,"AXSize") else{return nil}
    var r=CGRect.zero
    guard AXValueGetValue(p as! AXValue,.cgPoint,&r.origin), AXValueGetValue(s as! AXValue,.cgSize,&r.size) else{return nil}
    return r
}
func closeEnough(_ a:CGRect,_ b:CGRect)->Bool {
    abs(a.minX-b.minX)<2 && abs(a.minY-b.minY)<2 && abs(a.width-b.width)<2 && abs(a.height-b.height)<2
}
final class Win {
    private(set) var el:AXUIElement
    let id:ID, app:NSRunningApplication, original:CGRect
    var rect:CGRect, screen:String, title:String
    var bundle:String {app.bundleIdentifier ?? name}
    var name:String {app.localizedName ?? "窗口"}
    init(_ e:AXUIElement,_ i:ID,_ a:NSRunningApplication,_ r:CGRect,_ d:String){
        el=e;id=i;app=a;original=r;rect=r;screen=d;title=get(e,"AXTitle") as? String ?? ""
    }
    func refresh(from current:Win){
        // The system window ID can survive replacement of its AX element.
        // Keep the original frame for "restore and pause".
        el=current.el;rect=current.rect;title=current.title;screen=current.screen
    }
    func move(_ target:CGRect){
        var r=target
        if closeEnough(rect,r){return}
        let application=AXUIElementCreateApplication(app.processIdentifier)
        // Avoid sampling intermediate frames during accessibility resize animations.
        let enhanced=get(application,"AXEnhancedUserInterface") as? Bool == true
        if enhanced {set(application,"AXEnhancedUserInterface",kCFBooleanFalse)}
        defer {if enhanced {set(application,"AXEnhancedUserInterface",kCFBooleanTrue)}}
        let size=AXValueCreate(.cgSize,&r.size)!,point=AXValueCreate(.cgPoint,&r.origin)!
        if r.width<rect.width || r.height<rect.height {set(el,"AXSize",size)}
        if r.origin != rect.origin {set(el,"AXPosition",point)}
        if axRect(el)?.size != r.size {set(el,"AXSize",size)}
        if let actual=axRect(el) {rect=actual}
    }
    func raise(){
        app.activate(options:[])
        AXUIElementPerformAction(el,"AXRaise" as CFString)
        set(el,"AXMain",kCFBooleanTrue)
    }
}
struct Monitor:Identifiable,Codable {
    let id:String,name:String,frame:CGRect,visible:CGRect
    var estimated=false
    static func all()->[Monitor] {
        NSScreen.screens.map { s in
            let num=(s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as! NSNumber).uint32Value
            let uuid=CGDisplayCreateUUIDFromDisplayID(num).takeRetainedValue()
            return Monitor(id:CFUUIDCreateString(nil,uuid) as String,name:s.localizedName,frame:flip(s.frame),visible:flip(s.visibleFrame))
        }.sorted{$0.frame.minX<$1.frame.minX}
    }
}
func flip(_ r:CGRect)->CGRect {CGRect(x:r.minX,y:(NSScreen.screens.first?.frame.height ?? 0)-r.maxY,width:r.width,height:r.height)}
func onscreen()->[(ID,pid_t,CGRect)]{
    let list=CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],0) as? [[String:Any]] ?? []
    return list.compactMap { d in
        guard d["kCGWindowLayer"] as? Int==0,let pid=d["kCGWindowOwnerPID"] as? pid_t,pid != getpid(),let id=d["kCGWindowNumber"] as? ID,let bounds=d["kCGWindowBounds"] as? NSDictionary,let r=CGRect(dictionaryRepresentation:bounds),r.width>100,r.height>80 else{return nil}
        return (id,pid,r)
    }
}
// Safari can appear in the WindowServer list before AXWindows is ready.
// Retry individual missing IDs for a bounded interval, even with a stable
// window list. A second window must not extend the first one's deadline.
struct SafariDiscovery {
    static let bundle="com.apple.Safari"
    private var deadlines=[ID:TimeInterval]()
    private var next=TimeInterval.infinity
    func due(_ now:TimeInterval)->Bool {now>=next}
    func pending(_ id:ID,_ now:TimeInterval)->Bool {(deadlines[id] ?? 0)>now}
    mutating func update(_ unresolved:Set<ID>,at now:TimeInterval){
        deadlines=deadlines.filter{unresolved.contains($0.key)}
        for id in unresolved where deadlines[id]==nil {deadlines[id]=now+2.4}
        next=deadlines.values.contains(where:{$0>now}) ? now+0.25:.infinity
    }
}

func discover(_ app:NSRunningApplication,_ visible:Set<ID>,_ screens:[Monitor],
              unresolved:((Set<ID>)->Void)?=nil)->[Win] {
    let a=AXUIElementCreateApplication(app.processIdentifier)
    AXUIElementSetMessagingTimeout(a,0.15)
    var pending=visible
    let windows=(get(a,"AXWindows") as? [AXUIElement] ?? []).compactMap{ e -> Win? in
        var i:ID=0,can=DarwinBoolean(false)
        guard windowNumber(e,&i) == .success,visible.contains(i) else{return nil}
        guard let role=get(e,"AXSubrole") as? String else{
            if let kind=get(e,"AXRole") as? String,kind != "AXWindow" {pending.remove(i)}
            return nil
        }
        // A Safari browser can temporarily report AXDialog during restore.
        // Wait for the normal role rather than tiling dialogs or sheets.
        if role != "AXStandardWindow",app.bundleIdentifier==SafariDiscovery.bundle,
           (get(e,"AXIdentifier") as? String)?.hasPrefix("SafariWindow?")==true {return nil}
        guard role=="AXStandardWindow",get(e,"AXFullScreen") as? Bool != true,
              get(e,"AXMinimized") as? Bool != true else{
            pending.remove(i)
            return nil
        }
        guard AXUIElementIsAttributeSettable(e,"AXSize" as CFString,&can) == .success,can.boolValue,
              AXUIElementIsAttributeSettable(e,"AXPosition" as CFString,&can) == .success,can.boolValue,
              let r=axRect(e),let s=nearest(r,screens) else{return nil}
        pending.remove(i)
        return Win(e,i,app,r,s.id)
    }
    unresolved?(pending)
    return windows
}
func nearest(_ r:CGRect,_ screens:[Monitor])->Monitor? {
    func score(_ s:Monitor)->CGFloat {let i=s.frame.intersection(r);return i.width*i.height}
    return screens.max{score($0)<score($1)}
}

// AXMain follows focus, including when a history or detail window opens.
// Resolve the shell across all displays, including minimized windows.
struct ChatShell {
    static let names:[String:Set<String>]=[
        "com.tencent.weworkmac":["企业微信","企業微信","wecom","wework"],
        "com.tencent.xinwechat":["微信","wechat","weixin"],
        "com.tencent.qq":["qq","腾讯qq","騰訊qq"]
    ]
    private var pinned=[pid_t:ID]()
    static func choose(_ names:Set<String>,_ windows:[(ID,String)],previous:ID?)->ID? {
        if let previous,windows.contains(where:{$0.0==previous}) {return previous}
        return windows.compactMap { id,title -> ID? in
            let normalized=title.trimmingCharacters(in:.whitespacesAndNewlines).lowercased()
                .replacingOccurrences(of:#"^[(（]\d+\+?[)）]\s*|\s*[(（]\d+\+?[)）]$"#,with:"",options:.regularExpression)
            return names.contains(normalized) ? id:nil
        }.min()
    }
    mutating func primary(_ app:NSRunningApplication,names:Set<String>,visible:[Win])->ID? {
        let pid=app.processIdentifier
        if let id=pinned[pid],visible.contains(where:{$0.id==id}) {return id}
        let root=AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(root,0.15)
        guard let elements=get(root,"AXWindows") as? [AXUIElement] else{return nil}
        let candidates=elements.compactMap { el -> (ID,String)? in
            var id:ID=0
            guard windowNumber(el,&id) == .success,id != 0 else{return nil}
            return (id,get(el,"AXTitle") as? String ?? "")
        }
        let id=Self.choose(names,candidates,previous:pinned[pid])
        pinned[pid]=id
        return id
    }
}

// Viewer windows keep their application-provided frame and stacking order.
// Examine window metadata and control roles only, never messages or file contents.
enum Attachment {
    static let clients:Set<String> = ["com.electron.lark","com.alibaba.dingtalkmac","com.tinyspeck.slackmacgap","com.microsoft.teams2"]
    static let media=Set("jpg jpeg jpe jfif png apng webp gif heic heif tiff tif bmp avif svg ico dng pdf mov mp4 m4v mkv webm avi".split(separator:" ").map(String.init))
    static let files=media.union("doc docx xls xlsx ppt pptx csv txt rtf zip rar 7z mp3 wav m4a".split(separator:" ").map(String.init))
    static func matches(bundle:String,title:String,document:String="",identifier:String="",roles:Set<String>=[],secondary:Bool=false)->Bool {
        let app=bundle.lowercased(),t=title.lowercased().trimmingCharacters(in:.whitespacesAndNewlines)
        let id=identifier.lowercased()
        if id.contains("quicklookpanel") || id.contains("qlpreviewpanel") {return true}
        let path=document.split(separator:"?").first.map(String.init) ?? ""
        let ext=(path.removingPercentEncoding ?? path) as NSString
        let suffixes=t.components(separatedBy:" — ").flatMap{$0.components(separatedBy:" - ")}.map{($0 as NSString).pathExtension}
        if app=="com.apple.preview" {return media.contains(ext.pathExtension.lowercased()) || suffixes.contains(where:media.contains)}
        guard clients.contains(app) else{return false}
        if ["图片预览","查看图片","图片查看","照片查看","文件预览","视频预览","视频播放","附件预览","查看原图","图片和视频","image viewer","photo viewer","image preview","file preview","video player","attachment preview"].contains(where:t.contains) {return true}
        if ["imageviewer","imagepreview","pictureviewer","photobrowser","filepreview","attachmentpreview","videoplayer","picviewer","previewwindow"].contains(where:{id.contains($0) || path.lowercased().contains($0)}) {return true}
        if suffixes.contains(where:files.contains) || files.contains(ext.pathExtension.lowercased()) {return true}
        guard roles.isDisjoint(with:["AXTable","AXTextArea","AXOutline","AXList","AXSplitGroup","AXWebArea"]) else{return false}
        if roles.contains("AXImage") && secondary && ["","企业微信","微信","WeChat","WeCom","QQ","图片","视频"].contains(title) {return true}
        return false
    }

    static func isViewer(_ w:Win,secondary:Bool)->Bool {
        let app=w.bundle.lowercased()
        guard clients.contains(app) || app=="com.apple.preview" else{return false}
        let document=get(w.el,"AXDocument") as? String ?? ""
        let identifier=get(w.el,"AXIdentifier") as? String ?? ""
        if matches(bundle:app,title:w.title,document:document,identifier:identifier){return true}
        guard secondary,clients.contains(app) else{return false}
        var roles=Set<String>(),queue=[w.el],budget=36
        for _ in 0..<5 where !queue.isEmpty && budget>0 {
            var next=[AXUIElement]()
            for node in queue where budget>0 {
                var children:CFArray?
                guard AXUIElementCopyAttributeValues(node,"AXChildren" as CFString,0,min(12,budget),&children) == .success else{continue}
                for child in children as? [AXUIElement] ?? [] {
                    budget-=1
                    let role=get(child,"AXRole") as? String ?? ""
                    roles.insert(role)
                    if ["AXGroup","AXScrollArea","AXUnknown","AXLayoutArea"].contains(role){next.append(child)}
                }
            }
            queue=next
        }
        return matches(bundle:app,title:w.title,roles:roles,secondary:true)
    }
}
