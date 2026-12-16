import Darwin
import Cocoa
setbuf(stdout,nil)
let _=NSApplication.shared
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
let ws=discover(a,ids,ds)
print("AX",AXIsProcessTrusted(),ids,ws.count)
precondition(ws.count==4)
let d=ds.first{$0.id==ws[0].screen}!
e.prefs.screens[d.id]=Config()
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
e.barAction(11,window:ws[0].id)
precondition(e.zoom[d.id]==ws[0].id && closeEnough(axRect(ws[0].el)!,e.config(d.id).area(d.visible)))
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
e.change(d.id){$0=Config();$0.style = .rows;$0.limit=2;$0.scrollPanel=true;$0.continuous=false}
for first in [0,1,2,1,0] {
    let delta=first-e.pages[d.id]!.first
    if delta != 0 {e.turn(d.id,delta)}
    Thread.sleep(forTimeInterval:0.55)
    let expected=Set(e.order[first..<(first+2)])
    let visible=Set(onscreen().map{$0.0}).intersection(ids)
    precondition(visible==expected && e.panelHidden.count==2)
    print("viewport",first,visible)
}
e.change(d.id){$0.autoTile=false}
Thread.sleep(forTimeInterval:0.65)
precondition(e.pages[d.id]==nil && e.panelHidden.isEmpty && !e.scrolling(d.id))
precondition(Set(onscreen().map{$0.0}).isSuperset(of:ids))
e.change(d.id){$0.autoTile=true}
precondition(e.pages[d.id]?.count==2 && e.panelHidden.count==2)
print("Manual mode restored all panel windows and preserved layout")
if e.canCapture {
    func waitFor(_ duration:Double){RunLoop.main.run(until:Date().addingTimeInterval(duration))}
    e.change(d.id){$0.continuous=true}
    waitFor(0.8)
    let renderer=e.renderers[d.id]!
    let rail=renderer.rail!
    func verify(_ offset:CGFloat,_ index:Int){
        let deadline=Date().addingTimeInterval(4)
        while renderer.busy && Date()<deadline {waitFor(0.03)}
        precondition(!renderer.busy && renderer.canvas==nil && renderer.rail === rail)
        precondition(e.pages[d.id]!.position==offset && e.active==e.order[index])
        let expected=Set(e.order[Int(offset)..<(Int(offset)+2)])
        precondition(Set(onscreen().map{$0.0}).intersection(ids)==expected)
    }
    e.focus(e.order[3]);waitFor(0.07)
    e.focus(e.order[0]);verify(0,0)
    e.focus(e.order[3]);verify(2,3)
    e.scrollTo(d.id,1.3);waitFor(0.065)
    e.scrollTo(d.id,0.35);waitFor(0.06)
    e.focus(e.order[0]);verify(0,0)
    print("Continuous reversal, handoff, rail identity and focus passed")
} else {print("SKIP continuous native test: capture unavailable")}
e.pause(true)
precondition(e.layout.revisions.isEmpty && e.overlays.panels.isEmpty && e.renderers.isEmpty)
Thread.sleep(forTimeInterval:0.6)
for w in ws {precondition(closeEnough(axRect(w.el)!,w.original))}
print("PASS")
