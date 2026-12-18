import Cocoa

// Decode the original format rather than relying on the current encoder to
// reconstruct an obsolete option. Pass the saved setup into the native test.
func legacyPanelConfig() throws -> Config {
    let old="""
    {"style":"分行","limit":2,"gap":8,"ratio":0.5,"top":0,"bottom":0,"left":0,"right":0,
     "stack":true,"main":false,"swap":true,"scrollPanel":true,"continuous":false,"cuts":{}}
    """
    let json="""
    {"screens":{"portrait":\(old)},"defaults":\(old),"known":{},
     "grip":true,"border":true,"hover":false,"dim":false,"mods":0,
     "excluded":[],"rules":{},"minimum":{},
     "saved":{"工作":{"config":{"portrait":\(old)},
                      "slots":[{"app":"fixture","screen":"portrait","tile":1}]}}}
    """
    let prefs=try JSONDecoder().decode(Settings.self,from:Data(json.utf8))
    let setup=prefs.saved["工作"]!,restored=setup.config["portrait"]!
    precondition(restored==Config(style:.rows,limit:2,scrollPanel:true))
    precondition(prefs.screens["portrait"]==restored && prefs.defaults==restored)
    precondition(setup.slots.count==1 && setup.slots[0].app=="fixture")
    precondition(setup.slots[0].screen=="portrait" && setup.slots[0].tile==1)
    let saved=try JSONEncoder().encode(prefs)
    precondition(!String(decoding:saved,as:UTF8.self).contains("\"continuous\""))
    print("Legacy screen, default and saved setup decoded without obsolete scrolling preference")
    return restored
}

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
    func settle(_ offset:CGFloat,count:Int=2) {
        let target=e.sheet(d,e.pages[s]!)
        let canPark=count>1 && target.page.ids.indices.allSatisfy {
            EdgeParking.target(for:target.box($0).size,on:d,among:e.screens) != nil
        }
        let until=Date().addingTimeInterval(4)
        while e.renderers[s]?.busy==true && Date()<until {
            if canPark {precondition(e.renderers[s]?.waitingForAX==false)}
            wait(0.016)
        }
        let renderer=e.renderers[s]!,doc=renderer.latest!
        precondition(!renderer.busy && renderer.canvas==nil && abs(doc.page.position-offset)<0.0001)
        let selected:Int?=doc.page.customized ? nil:count
        precondition(doc.page.horizontal && e.pages[s]?.count==count && e.capacity(d).selected==selected)
        let expected=Set(doc.whole.map{doc.page.ids[$0]})
        precondition(Set(e.panelHidden.keys)==Set(e.order).subtracting(expected))
        if canPark {precondition(Set(e.edgeRows.keys)==Set(e.panelHidden.keys))}
        for k in doc.whole {
            let id=doc.page.ids[k],rect=axRect(e.wins[id]!.el)!
            precondition(get(e.wins[id]!.el,"AXMinimized") as? Bool==false)
            precondition(closeEnough(rect,doc.box(k)) && d.visible.contains(rect))
        }
        for (id,value) in e.edgeRows {
            let w=e.wins[id]!,rect=axRect(w.el)!
            precondition(!expected.contains(id) && get(w.el,"AXMinimized") as? Bool==false)
            precondition(EdgeParking.matches(rect,value.parked) && d.frame.intersection(rect).width<=1)
            precondition(e.screens.allSatisfy{$0.id==s || !$0.frame.intersects(rect)})
        }
    }
    func verifyZoom(_ index:Int) {
        let doc=e.renderers[s]!.latest!,id=doc.page.ids[index],w=e.wins[id]!
        let order=e.order,sizes=e.rowSizes[s],settings=e.prefs.screens
        let otherDisplays=e.layout.revisions.filter{$0.key != s}
        let parked=e.edgeRows.keys.filter{e.wins[$0]?.screen==s}
        let area=e.config(s).area(d.visible)
        precondition(doc.whole.contains(index) && closeEnough(axRect(w.el)!,doc.box(index)))
        func checkState(){
            precondition(e.order==order && e.prefs.screens==settings)
            precondition(e.layout.revisions.filter{$0.key != s}==otherDisplays)
            for key in parked {precondition(get(e.wins[key]!.el,"AXMinimized") as? Bool==false)}
        }
        func checkZoom(){
            checkState()
            precondition(e.zoom[s]==id && get(w.el,"AXMinimized") as? Bool==false)
            precondition(closeEnough(axRect(w.el)!,area))
        }
        e.barAction(11,window:id)
        checkZoom()
        // Simulate a fresh layout pass, then wait through both delayed AX checks.
        e.layout.invalidate(s);e.tile()
        checkZoom()
        wait(0.15);checkZoom()
        wait(0.26);checkZoom()
        precondition(onscreen().contains{$0.0==id && closeEnough($0.2,area)})
        e.barAction(11,window:id)
        settle(doc.page.position,count:doc.page.count)
        checkState()
        let restored=e.renderers[s]!.latest!
        precondition(e.zoom[s]==nil && e.rowSizes[s]==sizes && restored.page.ids==doc.page.ids)
        precondition(restored.track==doc.track && restored.whole==doc.whole && restored.slices==doc.slices)
        precondition(closeEnough(axRect(w.el)!,doc.box(index)))
    }
    e.change(s){$0=Config(style:.columns,limit:2,scrollPanel:true)}
    wait(0.45)
    e.scrollTo(s,0);settle(0)
    let rail=e.renderers[s]!.rail!
    // A displacement in a previous gesture must not send this window to
    // the Dock every time it leaves the viewport from now on.
    let displaced=e.order[3]
    if let entry=e.edgeRows[displaced],let w=e.wins[displaced] {
        var corner=entry.parked
        corner.origin.x=corner.minX<d.visible.minX ? d.visible.minX:d.visible.maxX-corner.width
        corner.origin.y=d.visible.maxY-corner.height
        for _ in 0..<2 {
            w.move(corner)
            precondition(e.retryEdge(w,entry,at:axRect(w.el)!))
            precondition(EdgeParking.matches(axRect(w.el)!,entry.parked))
        }
        precondition(!e.retryEdge(w,entry,at:corner))
        print("Background window re-parked after Dock clamp, repeat correction bounded")
    }
    e.renderers[s]!.constrained.insert(displaced)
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
    precondition(e.renderers[s]!.constrained.contains(displaced))
    e.focus(e.order[3]);settle(2)
    precondition(!e.renderers[s]!.constrained.contains(displaced))
    e.turn(s,-1);settle(1)
    e.scrollTo(s,0.5);settle(0.5)
    precondition(e.renderers[s]?.latest?.whole==[1])
    verifyZoom(1)
    e.focus(e.order[0]);settle(0)
    let original=e.wins[e.order[0]]!.rect,right=e.wins[e.order[1]]!.rect
    e.action(27)
    let wider=e.renderers[s]!.latest!
    precondition(wider.page.customized && wider.box(0).width>original.width && wider.box(1).width==right.width)
    precondition(e.capacity(d).selected==nil)
    e.focus(e.order[3]);settle(wider.limit)
    verifyZoom(2)
    e.focus(e.order[0]);settle(0)
    print("Window bar zoom and restore passed at a half-column offset and after custom sizing")
    e.action(10);settle(0)
    precondition(e.wins[e.order[0]]!.rect==original && e.wins[e.order[1]]!.rect==right)
    // Between single columns there are only previews. The focused fixture
    // may need the Dock here, but either preview must restore its real window.
    e.change(s){$0.limit=1}
    settle(0,count:1)
    e.scrollTo(s,0.5);settle(0.5,count:1)
    let strip=e.renderers[s]!,partial=strip.latest!
    precondition(partial.whole.isEmpty && partial.slices==[0,1] && strip.panels.count==2)
    let preview=strip.panels.last!.contentView as! SliceView
    preview.hit?(CGPoint(x:preview.bounds.midX,y:preview.bounds.midY))
    settle(1,count:1)
    precondition(e.active==e.order[1] && strip.panels.isEmpty)
    e.focus(e.order[0]);settle(0,count:1)
    precondition(e.active==e.order[0] && strip.panels.isEmpty)
    let captureAllowed=e.canCapture
    defer {e.canCapture=captureAllowed}
    e.canCapture=false
    e.change(s){$0.limit=2}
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
