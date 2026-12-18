import Cocoa

private func wheel(_ x:Int32,_ y:Int32,unit:CGScrollEventUnit = .pixel,phase:Int64=0)->NSEvent {
    let event=CGEvent(scrollWheelEvent2Source:nil,units:unit,wheelCount:2,wheel1:y,wheel2:x,wheel3:0)!
    event.setIntegerValueField(.scrollWheelEventScrollPhase,value:phase)
    return NSEvent(cgEvent:event)!
}

func testPanelInput(){
    let mouse=wheel(0,-1,unit:.line),trackpad=wheel(-78,3)
    precondition(ScrollInput.delta(trackpad,horizontal:true) == -78)
    precondition(ScrollInput.delta(trackpad,horizontal:false)==0)
    precondition(ScrollInput.delta(wheel(0,75),horizontal:true)==75)
    precondition(ScrollInput.delta(wheel(-2,74),horizontal:false)==74)
    precondition(ScrollInput.delta(mouse,horizontal:true) == -1)
    let input=ScrollInput()
    precondition(input.step(mouse,horizontal:true,on:"wide")==1)
    precondition(input.step(mouse,horizontal:true,on:"wide")==0)
    precondition(input.step(wheel(0,31),on:"tall") == -1)
    precondition(input.step(trackpad,horizontal:true,on:"wide")==1)
    precondition(input.step(trackpad,on:"tall")==0)
    precondition(input.motion(wheel(-16,2,phase:1),horizontal:true,on:"wide") == -16)
    precondition(input.motion(wheel(-3,12,phase:2),horizontal:true,on:"wide") == -3)
    precondition(input.motion(wheel(-3,12,phase:1),horizontal:true,on:"wide") == 12)
    let area=CGRect(x:-528,y:-1113,width:2032,height:1105)
    let sheet=Sheet(area:area,page:WindowPage(ids:[1,2,3],first:0,count:2,horizontal:true),gap:8)
    let center=CGPoint(x:area.midX,y:area.midY)
    precondition(sheet.acceptsScroll(at:center) && !sheet.at(0.5).acceptsScroll(at:center))
    precondition(!sheet.acceptsScroll(at:area.origin) && sheet.at(0.5).acceptsScroll(at:area.origin))
    print("Mouse wheel, horizontal and vertical precise events, native scroll regions and per-display stepping passed")
}

func testLandscapePanel(_ e:Engine,_ d:Monitor) {
    let s=d.id
    for other in e.screens where other.id != s && e.groups[other.id]?.isEmpty==false {
        e.change(other.id){$0.autoTile=false}
    }
    let before=e.prefs.screens
    for id in e.order {e.wins[id]!.screen=s}
    e.active=e.order[0]
    func wait(_ seconds:Double){RunLoop.main.run(until:Date().addingTimeInterval(seconds))}
    func settle(_ offset:CGFloat) {
        let until=Date().addingTimeInterval(4)
        while e.renderers[s]?.busy==true && Date()<until {wait(0.025)}
        let renderer=e.renderers[s]!,doc=renderer.latest!
        precondition(!renderer.busy && renderer.canvas==nil && abs(doc.page.position-offset)<0.0001)
        precondition(doc.page.horizontal && e.pages[s]?.count==2 && e.capacity(d).selected==2)
        let expected=Set(doc.whole.map{doc.page.ids[$0]})
        precondition(Set(e.panelHidden.keys)==Set(e.order).subtracting(expected))
        for k in doc.whole {
            let id=doc.page.ids[k],rect=axRect(e.wins[id]!.el)!
            precondition(closeEnough(rect,doc.box(k)) && d.visible.contains(rect))
        }
        for value in e.edgeRows.values {
            precondition(e.screens.allSatisfy{$0.id==s || !$0.frame.intersects(value.parked)})
        }
    }
    e.change(s){$0=Config(style:.columns,limit:2,scrollPanel:true,continuous:true)}
    wait(0.45)
    e.scrollTo(s,0);settle(0)
    let rail=e.renderers[s]!.rail!
    precondition(rail.bounds.width>rail.bounds.height)
    let first=e.renderers[s]!.latest!
    e.input(wheel(0,-1,unit:.line),s)
    let step=first.position(at:52)
    precondition(abs(e.pages[s]!.position-step)<0.0001)
    wait(0.05)
    e.input(wheel(-100,6),s)
    settle(first.position(at:152))
    e.input(wheel(150,0),s)
    wait(0.045)
    e.scrollTo(s,1.75);wait(0.05)
    e.scrollTo(s,0.5);settle(0.5)
    precondition(e.renderers[s]?.rail===rail && e.renderers[s]?.panels.count==2)
    e.focus(e.order[3]);settle(2)
    e.turn(s,-1);settle(1)
    e.focus(e.order[0]);settle(0)
    let original=e.wins[e.order[0]]!.rect,right=e.wins[e.order[1]]!.rect
    e.action(27)
    let wider=e.renderers[s]!.latest!
    precondition(wider.page.customized && wider.box(0).width>original.width && wider.box(1).width==right.width)
    precondition(e.capacity(d).selected==nil)
    e.action(10);settle(0)
    precondition(e.wins[e.order[0]]!.rect==original && e.wins[e.order[1]]!.rect==right)
    e.change(s){$0.continuous=false}
    wait(0.45)
    precondition(e.renderers[s]==nil && e.pages[s]?.horizontal==true)
    e.input(wheel(-48,0),s);wait(0.65)
    precondition(e.pages[s]?.first==1 && e.panelHidden.count==2)
    e.change(s){$0.scrollPanel=false}
    wait(0.65)
    precondition(e.renderers[s]==nil && e.pages[s]==nil && e.panelHidden.isEmpty && e.edgeRows.isEmpty)
    precondition(e.order.allSatisfy{get(e.wins[$0]!.el,"AXMinimized") as? Bool==false})
    // A stale three-column preset can need a fallback grid. Choosing
    // columns explicitly should now switch to two real columns.
    let bundle=e.wins[e.order[0]]!.bundle,saved=e.prefs.minimum[bundle]
    e.prefs.minimum[bundle]=CGSize(width:ceil(d.visible.width*0.40),height:300)
    e.change(s){$0.limit=3}
    let cap=e.capacity(d)
    precondition(cap.style == .grid && cap.selected==nil && !cap.available.contains(3))
    e.selectStyle(.columns,on:d)
    precondition(e.capacity(d).selected==2 && e.actualStyle[s] == .columns)
    e.prefs.minimum[bundle]=saved
    for other in e.screens where other.id != s {precondition(before[other.id]==e.prefs.screens[other.id])}
    print("Landscape AX handoff, fractional scrolling, reversal, column resize, discrete fallback and restore passed")
}
