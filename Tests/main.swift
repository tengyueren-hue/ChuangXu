import Darwin
import Cocoa
setbuf(stdout,nil)
let _=NSApplication.shared
testFixedResize()
testRowTrack()
testHorizontalSheet()
testHorizontalResize()
testPanelInput()
testCapacity()
do {
    var safari=SafariDiscovery()
    precondition(!safari.due(0))
    safari.update([10],at:1)
    precondition(!safari.due(1.1) && safari.due(1.32))
    safari.update([10,11],at:2)
    precondition(!safari.pending(10,3.5) && safari.pending(11,3.5))
    safari.update([10],at:3.5)
    precondition(!safari.due(5))
    safari.update([],at:6)
    safari.update([10],at:7)
    precondition(safari.due(7.32))
    safari.update([],at:7.33)
    precondition(!safari.due(8))
    print("Safari delayed AX readiness, separate deadlines and close/reopen passed")
}
do {
    let prior=WindowPage(ids:[10,11,12,13,14],first:1,count:3,position:1.25)
    var page=WindowPage(ids:prior.ids+[15],first:1,count:3,position:1)
    page.includeNewFront(15,previous:prior)
    precondition(page.visible==[13,14,15] && page.position==3 && page.ids==prior.ids+[15])
    var same=prior
    same.includeNewFront(14,previous:prior)
    precondition(same.position==1.25 && same.first==1)
    var leading=WindowPage(ids:[9]+prior.ids,first:2,count:3,position:2)
    leading.includeNewFront(9,previous:prior)
    precondition(leading.visible==[9,10,11] && leading.position==0)
    var restored=WindowPage(ids:[10,11,12,13,14,15],first:2,count:3,position:2.25)
    restored.show(15)
    precondition(restored.first==3 && restored.position==3 && restored.visible.last==15)
    restored.show(10)
    precondition(restored.first==0 && restored.position==0)
    print("New foreground windows stay in view without reordering or resetting existing rows")
}
do {
    func display(_ x:CGFloat,_ y:CGFloat=0)->Monitor {
        let box=CGRect(x:x,y:y,width:1080,height:1920)
        return Monitor(id:String(describing:x),name:"test",frame:box,visible:box)
    }
    let d=display(0),left=display(-1080),right=display(1080)
    let size=CGSize(width:1060,height:600)
    let r=EdgeParking.target(for:size,on:d,among:[left,d])!
    precondition(r.minX==1079 && d.frame.intersection(r).width==1)
    precondition(EdgeParking.target(for:size,on:d,among:[d,right])!.maxX==1)
    precondition(EdgeParking.target(for:size,on:d,among:[left,d,right])==nil)
    precondition(EdgeParking.target(for:size,on:d,among:[left,d,display(1080,2048)])==nil)
    precondition(!EdgeParking.matches(r.offsetBy(dx:-1,dy:0),r))
    print("Exterior edge selection and adjacent-screen exclusion passed")
}
do {
    func display(_ name:String,_ frame:CGRect,_ menu:CGFloat=0)->Monitor {
        Monitor(id:name,name:name,frame:frame,visible:frame.divided(atDistance:menu,from:.minYEdge).remainder)
    }
    let wide=display("wide",CGRect(x:-536,y:-1152,width:2048,height:1152),31)
    let tall=display("portrait",CGRect(x:1512,y:-1152,width:1080,height:1920),31)
    let laptop=display("lower",CGRect(x:0,y:0,width:1512,height:982),34)
    let screens=[wide,tall,laptop]
    let target=EdgeParking.target(for:CGSize(width:1012,height:1105),on:wide,among:screens)!
    precondition(target.minX == -1547 && target.minY == -32)
    for titleBar:CGFloat in [32,38,46,64] {
        let actual=target.offsetBy(dx:0,dy:32-titleBar)
        precondition(EdgeParking.accepts(actual,for:target,on:wide,among:screens))
        precondition(EdgeParking.matches(actual,target)==(titleBar==32))
        for offset:CGFloat in [-1,1] {
            precondition(!EdgeParking.accepts(actual.offsetBy(dx:offset,dy:0),for:target,on:wide,among:screens))
        }
    }
    // The requested rectangle is clear, but a taller title bar can move the
    // window into a neighbouring monitor that ends just above that corner.
    let neighbor=display("offset",CGRect(x:-1560,y:-1064,width:1024,height:1024))
    let adjusted=target.offsetBy(dx:0,dy:-14)
    let corner=CGRect(x:-536,y:-1105,width:1012,height:1105)
    let entry=EdgeParking(pid:1,home:corner.offsetBy(dx:8,dy:-8),parked:target)
    precondition(entry.clamped(corner,to:wide.visible))
    precondition(!entry.clamped(entry.home,to:wide.visible))
    precondition(!entry.clamped(corner.offsetBy(dx:1,dy:0),to:wide.visible))
    precondition(!entry.clamped(corner.insetBy(dx:0,dy:8),to:wide.visible))
    let right=EdgeParking(pid:1,home:corner,parked:EdgeParking.target(for:corner.size,on:wide,among:[wide])!)
    precondition(right.clamped(corner.offsetBy(dx:1036,dy:0),to:wide.visible))
    precondition(EdgeParking.accepts(target,for:target,on:wide,among:screens+[neighbor]))
    precondition(!EdgeParking.accepts(adjusted,for:target,on:wide,among:screens+[neighbor]))
    precondition(!EdgeParking.accepts(target.insetBy(dx:0,dy:5),for:target,on:wide,among:screens))
    print("Horizontal edge parking accepts title-bar adjustments without relaxing recovery or leaking onto other screens")
}
do {
    var c=Config()
    let portrait=CGRect(x:1512,y:-1121,width:1080,height:1889)
    let landscape=CGRect(x:0,y:0,width:2048,height:1121)
    for style in Style.allCases {
        c.style=style
        precondition(c.usesRows(on:portrait)==(style == .rows || style == .columns))
        precondition(c.usesRows(on:landscape)==(style == .rows))
    }
}
do {
    for (bundle,name) in [("com.tencent.weworkmac","企业微信"),("com.tencent.xinwechat","微信"),("com.tencent.qq","QQ")] {
        let names=ChatShell.names[bundle]!
        let other:[(ID,String)]=[(8784,""),(8810,"聊天记录"),(8811,"图片查看器"),(8812,"独立会话"),(8813,"设置")]
        precondition(ChatShell.choose(names,other,previous:nil)==nil)
        precondition(ChatShell.choose(names,other+[(186,name)],previous:nil)==186)
        precondition(ChatShell.choose(names,[(9000,name),(186,"")],previous:186)==186)
        precondition(ChatShell.choose(names,other,previous:186)==nil)
        precondition(ChatShell.choose(names,[(9900,name+" (12)")],previous:186)==9900)
    }
    precondition(ChatShell.names["com.google.chrome"]==nil)
    print("Chat primary window checks passed")
    precondition(Attachment.matches(bundle:"com.electron.lark",title:"示例.JPG"))
    precondition(Attachment.matches(bundle:"com.apple.Preview",title:"",document:"file:///tmp/a.HEIC"))
    precondition(!Attachment.matches(bundle:"com.google.Chrome",title:"项目.pdf"))
    precondition(!Attachment.matches(bundle:"com.apple.finder",title:"图像.png"))
    print("Attachment checks passed")
}
do {
    let display=CGRect(x:-536,y:-1121,width:2048,height:1121)
    var cfg=Config();cfg.style = .columns;cfg.limit=2;cfg.cuts["分栏2"]=0.814229249
    let area=cfg.area(display)
    let chrome=CGSize(width:440,height:469),figma=CGSize(width:900,height:600)
    for sizes in [[chrome,figma],[figma,chrome]] {
        let boxes=fitTiles(cfg,display,sizes)!.plan.boxes
        precondition(boxes.count==2 && boxes[0]!.maxX+8==boxes[1]!.minX)
        let b=boxes[0]!
        var oversized=b;oversized.size.height=1113
        precondition(confirmedMinimum(sizes[0],target:b,actual:oversized,area:area)==sizes[0])
        precondition(confirmedMinimum(sizes[0],target:b,actual:area,area:area)==sizes[0])
    }
    let target=CGRect(x:0,y:0,width:440,height:1105)
    var limited=target;limited.size.width=626
    precondition(confirmedMinimum(chrome,target:target,actual:limited,area:area).width==626)
    print("M27P two-column constraints passed")
}
do {
    var seq=TabSequence()
    precondition(seq.ordered([1,2,3,4],slot:"B")==[1,2,3,4])
    precondition(seq.ordered([2,3,4,1],slot:"B")==[1,2,3,4])
    precondition(seq.ordered([3,4,1,5],slot:"B")==[1,3,4,5])
    let screen=CGRect(x:-536,y:-1121,width:2048,height:1121)
    for x in [screen.minX,screen.midX,screen.maxX] {
        for y in [screen.minY,screen.midY,screen.maxY] {
            for stacked in [true,false] {
                let frame=WindowBar.placement(anchor:CGRect(x:x,y:y,width:36,height:8),visible:screen,stacked:stacked)
                precondition(screen.contains(frame) && frame.height==(stacked ? 80:46))
            }
        }
    }
    print("Stable tab order and 18 window bar placements passed")
}
var count=0
for (x,y) in [(1512,891),(1080,1889),(2560,1440),(3440,1440),(5120,1440)] {
    let r=CGRect(x:-x,y:-200,width:x,height:y)
    for style in Style.allCases {for n in 1...5 {for ratio in [0.5,0.6,2.0/3] {for gap in [0.0,8,24] {
        var c=Config();c.style=style;c.limit=n;c.gap=gap;c.ratio=ratio;c.bottom=35
        if let p=layout(c,r,Array(repeating:CGSize(width:440,height:300),count:n)){
            precondition(p.boxes.count==n)
            for (i,b) in p.boxes {
                precondition(c.area(r).contains(b) && b.width>=440 && b.height>=300)
                for (j,o) in p.boxes where j != i {let a=b.intersection(o);precondition(a.width*a.height==0)}
            }
            count+=1
        }
    }}}}
}
print(count,"valid layouts")
let trio=[CGSize(width:626,height:469),CGSize(width:820,height:580),CGSize(width:900,height:600)]
for first in 0..<3 {
    for second in 0..<3 where first != second {
        let sizes=[trio[first],trio[second],trio[3-first-second]]
        for width in [2048,2560] {
            for mode in [Style.grid,.columns] {
                var c=Config();c.limit=3;c.style=mode
                let r=CGRect(x:-536,y:-1121,width:width,height:1121)
                let result=fitTiles(c,r,sizes)!
                precondition(result.plan.boxes.count==3)
                if mode == .columns {precondition(result.style == (width==2048 ? .grid:.columns))}
                for (i,b) in result.plan.boxes {
                    let minSize=sizes[result.indices[i]]
                    precondition(b.width>=minSize.width && b.height>=minSize.height && r.contains(b))
                    for (j,other) in result.plan.boxes where i != j {precondition(!b.intersects(other))}
                }
            }
        }
    }
}
print("24 three-window arrangements passed")
let bounds=CGRect(x:1522,y:-1111,width:1060,height:1869)
for n in 0...200 {
    let offset=Double(n)/100
    let page=WindowPage(ids:[1,2,3,4],first:n/100,count:2,position:offset)
    let doc=Sheet(area:bounds,page:page,gap:10)
    precondition(doc.whole.count>=1)
    for i in 0..<3 {precondition(doc.box(i+1).minY-doc.box(i).maxY==10)}
    if n==50 {
        precondition(doc.whole==[1] && doc.slices==[0,1,2])
        precondition(doc.box(0).minY<bounds.minY && doc.box(2).maxY>bounds.maxY)
    }
}
let longSheet=Sheet(area:bounds,page:WindowPage(ids:Array(1...11),first:0,count:3,heights:[605,604,640]),gap:10)
for x in stride(from:CGFloat(0),through:8,by:0.01) {
    precondition(abs(longSheet.position(at:longSheet.distance(x))-x)<0.000001)
}
print("201 continuous positions and multi-cycle point mapping passed")
for minimums:[CGFloat] in [[580,600,640,555],[640,600,580,555],[580,555,600,640],[300,300,300,300]] {
    let h=rowHeights(minimums,count:3,area:1869,gap:10)!
    let page=WindowPage(ids:[1,2,3,4],first:0,count:3,heights:h)
    for position in 0...100 {
        var current=page;current.position=Double(position)/100
        let doc=Sheet(area:bounds,page:current,gap:10)
        let y=doc.distance(current.position)
        precondition(abs(doc.position(at:y)-current.position)<0.000001)
        for step:CGFloat in [-105,45,220] {
            let expected=max(0,min(doc.distance(doc.limit),y+step))
            precondition(abs(doc.distance(doc.position(at:y+step))-expected)<0.000001)
        }
        for i in 0..<4 {
            precondition(doc.box(i).height>=minimums[i])
            if i>0 {precondition(doc.box(i).minY-doc.box(i-1).maxY==10)}
        }
        if position==100 {precondition(doc.box(3).maxY==bounds.maxY && doc.whole==[1,2,3])}
    }
}
print("404 constrained row positions passed")
let e=Engine.shared
e.recoverEdges()
do {
    let initial=e.prefs
    e.prefs.keyOverrides=nil
    for prefix in 0...2 {
        e.prefs.mods=prefix
        precondition(Set(Hotkeys.codes.indices.map(Hotkeys.shortcut)).count==Hotkeys.codes.count)
    }
    let key=NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[.command,.shift],timestamp:0,windowNumber:0,context:nil,characters:"k",charactersIgnoringModifiers:"k",isARepeat:false,keyCode:40)!
    precondition(Hotkeys.capture(key)?.display=="⇧⌘K")
    e.prefs.keyOverrides=[29:Hotkeys.capture(key)!]
    let saved=try JSONDecoder().decode(Settings.self,from:JSONEncoder().encode(e.prefs))
    precondition(saved.keyOverrides?[29]?.display=="⇧⌘K")
    e.prefs.recordActivity=false
    let before=e.activity
    e.count("测试")
    precondition(e.activity==before)
    e.prefs.linkedInsets=true
    if let primary=e.screens.first {
        e.change(primary.id){$0.top=47;$0.right=35}
        for d in e.screens {
            precondition(e.config(d.id).top==47 && e.config(d.id).right==35)
            precondition(e.config(d.id).tiles==(initial.screens[d.id] ?? initial.defaults).tiles)
        }
    }
    e.prefs=initial
    print("Shortcut, linked insets and activity checks passed")
}
print(e.prefs.known.values.map{($0.name,e.config($0.id).limit)})

let ds=e.screens
let launch=Process();launch.executableURL=URL(fileURLWithPath:CommandLine.arguments[1]);try launch.run()
defer{launch.terminate()}
Thread.sleep(forTimeInterval:1)
let a=NSRunningApplication(processIdentifier:launch.processIdentifier)!
let ids=Set(onscreen().filter{$0.1==a.processIdentifier}.map{$0.0})
var pendingAX=Set<ID>()
let ws=discover(a,ids.union([ID.max]),ds){pendingAX=$0}
precondition(pendingAX==[ID.max])
print("AX",AXIsProcessTrusted(),ids,ws.count)
precondition(ws.count==4)
let d=ds.first{$0.id==ws[0].screen}!
for display in ds {e.prefs.screens[display.id]=Config()}
e.enabled=true;e.order=ws.map{$0.id};e.wins=Dictionary(uniqueKeysWithValues:ws.map{($0.id,$0)})
for style in Style.allCases {
    e.change(d.id){$0.style=style;$0.limit=4}
    let boxes=e.plans[d.id]!.boxes
    print(style,boxes)
    for (k,g) in e.groups[d.id]!.enumerated(){for i in g{
        let r=axRect(e.wins[i]!.el)!
        precondition(closeEnough(r,boxes[k]!))
    }}
}
e.change(d.id){$0.style = .grid;$0.limit=2}

precondition(e.groups[d.id]!.count==2)
let revisions=e.layout.revisions
let snapshot=ws.map{($0.id,$0.app.processIdentifier,$0.rect)}
precondition(e.canReuseWindows(snapshot))
precondition(!e.canReuseWindows([(ws[0].id,a.processIdentifier,CGRect.zero)]))
e.prefs.rules[ws[0].bundle]=["nonmatching-title"]
precondition(!e.canReuseWindows(snapshot))
e.prefs.rules[ws[0].bundle]=nil
e.active=ws[0].id
e.prefs.border=true;e.prefs.outline="全部窗口"
e.tile()
let decorations=e.overlays.panels.mapValues{ObjectIdentifier($0)}
precondition(!decorations.isEmpty)
for _ in 0..<20 {e.tile()}
precondition(e.layout.revisions==revisions && decorations==e.overlays.panels.mapValues{ObjectIdentifier($0)})
print("20 unchanged refreshes reused all layouts and decorations")
func checkSidebarClose(_ w:Win){
    let target=w.rect
    var narrow=target
    narrow.size.width *= 0.67
    w.move(narrow)
    precondition(w.rect.width < target.width-3)
    e.restoreShrink(w,observed:w.rect)
    precondition(closeEnough(axRect(w.el)!,target))
}
checkSidebarClose(ws[0])
e.barAction(11,window:ws[0].id)
precondition(e.zoom[d.id]==ws[0].id && closeEnough(axRect(ws[0].el)!,e.config(d.id).area(d.visible)))
checkSidebarClose(ws[0])
print("Sidebar shrink restored in tiled and zoom modes")
e.barAction(11,window:ws[0].id)
precondition(e.zoom[d.id]==nil)
e.barAction(12,window:ws[0].id)
precondition(e.floating.contains(ws[0].id))
e.barAction(12,window:ws[0].id)
precondition(e.floating.isEmpty)
print("Focus, restore, float and retile passed")
let one=ws[0],two=ws[1],before=one.rect
let target=CGPoint(x:two.rect.midX,y:two.rect.midY)
one.rect=one.rect.offsetBy(dx:500,dy:0)
e.handleDrop(one,before,false,at:target)
precondition(e.order.first==two.id)
precondition(closeEnough(two.rect,before))
let old=two.rect
two.move(CGRect(x:old.minX,y:old.minY,width:old.width+70,height:old.height))
e.handleDrop(two,old,false)
print("resize",old,two.rect,e.config(d.id),e.plans[d.id]!.seams)
precondition(two.rect.width==old.width+70)
if ds.count>=3 {
    let external=ds.filter{$0.id != d.id}
    for (j,m) in external.prefix(2).enumerated() {
        ws[j+2].screen=m.id
        e.change(m.id){$0.style = j==0 ? .columns:.side;$0.limit=j+2;$0.gap=Double(16+j*4)}
    }
    for w in ws {print(w.screen,axRect(w.el)!,w.rect)}
    let a=ws[2].rect,b=ws[3].rect
    for w in ws {precondition(closeEnough(axRect(w.el)!,e.plans[w.screen]!.boxes[e.groups[w.screen]!.firstIndex{$0.contains(w.id)}!]!))}
    let originalRevisions=e.layout.revisions
    e.change(d.id){$0.style = .rows;$0.gap=14}
    for m in external {precondition(e.layout.revisions[m.id]==originalRevisions[m.id])}
    precondition(e.layout.revisions[d.id] != originalRevisions[d.id])
    let beforeDrag=e.layout.revisions
    for gap in 5...14 {e.change(d.id,interactive:true){$0.gap=Double(gap)}}
    e.flushLayout()
    precondition(e.layout.revisions==beforeDrag)
    print("Independent revisions and coalesced gap preview passed")
    precondition(closeEnough(axRect(ws[2].el)!,a) && closeEnough(axRect(ws[3].el)!,b))
    let again=Engine()
    for m in ds {precondition(again.config(m.id).gap==e.config(m.id).gap && again.config(m.id).style==e.config(m.id).style)}
    print("3 displays independently configured, persisted")
    let manual=external[0],other=external[1]
    e.change(manual.id){$0.autoTile=false}
    precondition(e.groups[manual.id]==nil && e.plans[manual.id]==nil)
    let free=CGRect(x:manual.visible.minX+72,y:manual.visible.minY+70,width:518,height:395)
    ws[2].move(free)
    e.change(d.id){$0.gap=17}
    precondition(closeEnough(axRect(ws[2].el)!,free) && closeEnough(axRect(ws[3].el)!,b))
    let persisted=Engine()
    precondition(!persisted.config(manual.id).tiles && persisted.config(other.id).tiles && persisted.config(d.id).tiles)
    let drag=ws[1],initial=drag.rect
    let dropped=free.offsetBy(dx:65,dy:85)
    drag.move(dropped)
    e.handleDrop(drag,initial,false,at:CGPoint(x:dropped.midX,y:dropped.minY+12))
    precondition(drag.screen==manual.id && closeEnough(axRect(drag.el)!,dropped))
    precondition(closeEnough(axRect(ws[2].el)!,free))
    drag.move(initial)
    e.handleDrop(drag,dropped,false,at:CGPoint(x:initial.midX,y:initial.minY+12))
    precondition(drag.screen==d.id && e.groups[d.id]!.contains{$0.contains(drag.id)})
    precondition(closeEnough(axRect(ws[2].el)!,free))
    e.change(manual.id){$0.autoTile=true}
    precondition(closeEnough(axRect(ws[2].el)!,a))
    precondition(e.destination(manual).target==nil)
    e.change(manual.id){$0.limit=1;$0.swap=true}
    precondition(e.destination(manual).target==ws[2].id && e.destination(manual).swap)
    e.change(manual.id){$0.autoTile=false}
    precondition(e.destination(manual).subtitle=="手动" && e.destination(manual).target==nil)
    e.change(manual.id){$0.autoTile=true;$0.limit=2}
    print("Manual display persisted, cross-display drop both ways and re-enable passed")
}
for w in ws {w.screen=d.id}
let legacyPanel=try legacyPanelConfig()
let captureAllowed=e.canCapture
e.canCapture=false
e.change(d.id){$0=legacyPanel}
precondition(e.scrolling(d.id) && !e.continuousRows(d.id) && e.renderers[d.id]==nil)
for first in [0,1,2,1,0] {
    let delta=first-e.pages[d.id]!.first
    if delta != 0 {e.turn(d.id,delta)}
    // Dock duration varies with load and the system's animation settings.
    let expected=Set(e.order[first..<(first+2)])
    let deadline=Date().addingTimeInterval(2)
    var visible=Set<ID>()
    var ready=false
    repeat {
        Thread.sleep(forTimeInterval:0.05)
        let frames=onscreen().filter{ids.contains($0.0)}
        visible=Set(frames.map{$0.0})
        ready=visible==expected && frames.allSatisfy{closeEnough($0.2,e.wins[$0.0]!.rect)}
    } while !ready && Date()<deadline
    precondition(ready && e.panelHidden.count==2,"visible=\(visible), expected=\(expected), hidden=\(e.panelHidden.keys)")
    print("viewport",first,visible)
}
e.change(d.id){$0.autoTile=false}
Thread.sleep(forTimeInterval:0.65)
precondition(e.pages[d.id]==nil && e.panelHidden.isEmpty && !e.scrolling(d.id))
precondition(Set(onscreen().map{$0.0}).isSuperset(of:ids))
e.change(d.id){$0.autoTile=true}
precondition(e.pages[d.id]?.count==2 && e.panelHidden.count==2)
print("Manual mode restored all panel windows and preserved layout")
e.canCapture=captureAllowed
if e.canCapture {
    func waitFor(_ duration:Double){RunLoop.main.run(until:Date().addingTimeInterval(duration))}
    e.change(d.id){$0=legacyPanel}
    precondition(e.continuousRows(d.id) && e.renderers[d.id] != nil)
    waitFor(0.8)
    // Reproduce an interrupted minimization. The pending handoff must not
    // trust a cached hidden marker when the native window is visible again.
    let restored=e.order[3]
    if e.edgeRows[restored]==nil {
        set(e.wins[restored]!.el,"AXMinimized",kCFBooleanFalse)
        waitFor(0.55)
        precondition(e.panelHidden[restored] != nil && get(e.wins[restored]!.el,"AXMinimized") as? Bool==false)
    }
    let renderer=e.renderers[d.id]!
    let rail=renderer.rail!
    func verify(_ offset:CGFloat,_ index:Int){
        let deadline=Date().addingTimeInterval(4)
        while renderer.busy && Date()<deadline {waitFor(0.03)}
        precondition(!renderer.busy && renderer.canvas==nil && renderer.rail === rail)
        precondition(e.pages[d.id]!.position==offset && e.active==e.order[index])
        let expected=Set(e.order[Int(offset)..<(Int(offset)+2)])
        let native=onscreen().filter{ids.contains($0.0)}
        let visible=Set(native.filter{$0.2.intersection(d.frame).width>1}.map{$0.0})
        precondition(visible==expected && Set(e.panelHidden.keys)==ids.subtracting(expected),
                     "offset=\(offset), expected=\(expected), hidden=\(e.panelHidden.keys), native=\(native)")
        for (id,entry) in e.edgeRows {
            precondition(!expected.contains(id))
            precondition(get(e.wins[id]!.el,"AXMinimized") as? Bool==false)
            precondition(EdgeParking.matches(axRect(e.wins[id]!.el)!,entry.parked))
            precondition(ds.allSatisfy{$0.id==d.id || !$0.frame.intersects(entry.parked)})
        }
    }
    e.focus(e.order[3]);waitFor(0.07)
    e.focus(e.order[0]);verify(0,0)
    e.focus(e.order[3]);verify(2,3)
    e.scrollTo(d.id,1.3);waitFor(0.065)
    e.scrollTo(d.id,0.35);waitFor(0.06)
    e.focus(e.order[0]);verify(0,0)
    print("Continuous reversal, handoff, rail identity and focus passed")
    if let outer=ds.first(where:{$0.frame.height>$0.frame.width && $0.frame.maxX==ds.map{$0.frame.maxX}.max()}) {
        e.change(d.id){$0.autoTile=false}
        precondition(e.edgeRows.isEmpty)
        for w in ws {w.screen=outer.id}
        e.change(outer.id){$0=Config();$0.style = .rows;$0.limit=3;$0.scrollPanel=true}
        waitFor(0.65)
        let sheet=e.renderers[outer.id]!
        func stopAt(_ offset:CGFloat,_ count:Int){
            e.scrollTo(outer.id,offset)
            let limit=Date().addingTimeInterval(3)
            while sheet.busy && Date()<limit {
                waitFor(0.016)
                precondition(!sheet.waitingForAX)
            }
            precondition(!sheet.busy && sheet.canvas==nil && e.pages[outer.id]?.position==offset)
            precondition(e.edgeRows.count==count && e.panelHidden.count==count)
            for w in ws {
                precondition(get(w.el,"AXMinimized") as? Bool==false)
                let frame=axRect(w.el)!
                if let entry=e.edgeRows[w.id] {
                    precondition(EdgeParking.matches(frame,entry.parked))
                } else {
                    let i=e.order.firstIndex(of:w.id)!
                    precondition(closeEnough(frame,sheet.latest!.box(i)))
                }
            }
        }
        stopAt(0,1);stopAt(0.5,2)
        let owner=e.wins[e.order[1]]!,beforeZoom=owner.rect
        let hidden=e.edgeRows.mapValues(\.parked)
        e.barAction(11,window:owner.id)
        // Some apps reapply an old frame after the initial resize.
        owner.move(beforeZoom)
        waitFor(0.44)
        precondition(e.zoom[outer.id]==owner.id && e.active==owner.id)
        precondition(closeEnough(axRect(owner.el)!,e.config(outer.id).area(outer.visible)))
        precondition(e.edgeRows.mapValues(\.parked)==hidden && sheet.panels.isEmpty)
        e.turn(outer.id,1)
        precondition(e.pages[outer.id]?.position==0.5)
        e.barAction(11,window:owner.id)
        precondition(e.pages[outer.id]?.position==0.5 && closeEnough(axRect(owner.el)!,beforeZoom))
        stopAt(0.5,2)
        e.barAction(11,window:owner.id)
        e.focus(e.order.last!)
        precondition(e.zoom[outer.id]==nil && e.active==e.order.last && e.pages[outer.id]?.position==1)
        print("Portrait zoom, delayed frame correction, restore and deliberate window switch passed")
        stopAt(1,1);stopAt(0,1)
        var rediscovered=e.wins
        let parkedID=e.edgeRows.keys.first!
        rediscovered[parkedID]=nil
        e.retainPanelWindows(&rediscovered,visible:ids)
        precondition(rediscovered[parkedID] != nil)
        precondition(e.edgeRows.count==1 && e.pages[outer.id]?.position==0)
        // A Dock restore can arrive between discarding and rebuilding a sheet.
        e.discardSheet(outer.id)
        e.reveal(parkedID)
        e.tile()
        precondition(e.pages[outer.id]?.position==1 && e.panelHidden[parkedID]==nil)
        precondition(outer.visible.contains(axRect(e.wins[parkedID]!.el)!))
        e.change(outer.id){$0.autoTile=false}
        precondition(e.panelHidden.isEmpty && e.edgeRows.isEmpty && UserDefaults.standard.data(forKey:"edgeRows")==nil)
        for w in ws {precondition(outer.visible.contains(axRect(w.el)!))}
        e.change(outer.id){$0.autoTile=true}
        precondition(e.edgeRows.count==1)
        let saved=e.edgeRows.first!
        e.trusted=false
        e.change(outer.id){$0.autoTile=false}
        precondition(e.edgeRows.isEmpty && e.edgeJournal.count==1)
        e.trusted=true
        e.recoverEdges()
        precondition(e.edgeJournal.isEmpty && closeEnough(axRect(e.wins[saved.key]!.el)!,saved.value.home))
        e.change(outer.id){$0.autoTile=true}
        print("Portrait 4-window continuous scrolling, partial rows and disable/restore without Dock passed")
        testPortraitResize(e,outer)
    }
    if let wide=ds.first(where:{$0.visible.width>$0.visible.height && $0.visible.width>=1000}) {
        testLandscapePanel(e,wide)
    }
} else {print("SKIP continuous native test: capture unavailable")}
precondition(e.canCapture==captureAllowed)
e.pause(true)
precondition(e.layout.revisions.isEmpty && e.overlays.panels.isEmpty && e.renderers.isEmpty)
Thread.sleep(forTimeInterval:0.6)
for w in ws {precondition(closeEnough(axRect(w.el)!,w.original))}
print("PASS")
