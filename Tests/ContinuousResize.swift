import Cocoa

func testRowTrack(){
    let area=CGRect(x:1522,y:-1111,width:1060,height:1869)
    for n in 3...9 {
        for index in 0..<n {
            let ids=(0..<n).map{ID($0+1)}
            var page=WindowPage(ids:ids,first:0,count:3,heights:[605,604,640])
            let before=Sheet(area:area,page:page,gap:10)
            let newHeight=before.box(index).height+130
            page.applyHeights([ids[index]:newHeight],minimums:Array(repeating:300,count:n),area:area,gap:10)
            let track=page.custom!
            precondition(page.overflow && track.travel==before.track.travel+130)
            for i in 0..<n {
                let h=track.starts[i+1]-track.starts[i]-10
                precondition(h==(index==i ? newHeight:before.box(i).height))
                page.seek(track.aligned(i,from:page.position))
                precondition(Sheet(area:area,page:page,gap:10).whole.contains(i))
            }
            for part in 0...60 {
                let y=track.travel*CGFloat(part)/60
                page.seek(track.position(at:y))
                let doc=Sheet(area:area,page:page,gap:10)
                precondition(abs(doc.distance(page.position)-y)<0.00001)
                precondition(abs(page.railPosition(page.railStart)-page.position)<0.00001)
                precondition(page.visible==doc.slices.map{ids[$0]})
            }
            precondition(abs(page.railLength+page.railStart-1)<0.00001)
            precondition(Sheet(area:area,page:page,gap:10).box(n-1).maxY==area.maxY)
        }
    }
    var page=WindowPage(ids:[1,2],first:0,count:2,heights:[930,929])
    page.applyHeights([1:1600,2:200],minimums:[300,340],area:area,gap:10)
    page.anchor(1,top:area.maxY-340,area:area)
    let doc=Sheet(area:area,page:page,gap:10)
    precondition(doc.box(1).height==340 && doc.box(1).maxY==area.maxY)
    precondition(doc.box(0).height==1600)
    page.applyHeights([1:720],minimums:[300,300],area:area,gap:10)
    page.seek(10)
    precondition(page.maxPosition==0 && !page.overflow && page.visible==[1,2])
    print("Independent heights, constrained rows, rail and exact bottom stop passed")
}

func testPortraitResize(_ e:Engine,_ display:Monitor){
    let s=display.id
    let savedOrder=e.order
    e.change(s){$0=Config();$0.style = .rows;$0.limit=4;$0.scrollPanel=true;$0.gap=10}
    let baseline=e.order.map{e.wins[$0]!.rect}
    let a=e.wins[e.order[0]]!
    let b=e.wins[e.order[1]]!
    let other=e.screens.first{$0.id != s}!
    let untouched=e.config(other.id)
    let initial=baseline[0]
    e.active=a.id
    var enlarged=initial
    enlarged.size.height+=90
    a.move(enlarged)
    e.previewResize(a,from:initial,to:a.rect)
    precondition(e.resizing==a.id && closeEnough(axRect(b.el)!,baseline[1].offsetBy(dx:0,dy:90)))
    e.resizing=nil
    e.handleDrop(a,initial,false)
    let page=e.pages[s]!,doc=e.sheet(display,page)
    precondition(page.customized && page.overflow && page.count==4 && doc.track.travel==90)
    precondition(doc.box(0)==enlarged)
    for i in 1...3 {precondition(doc.box(i).height==baseline[i].height)}
    e.scrollTo(s,100)
    let end=Date().addingTimeInterval(3)
    while e.renderers[s]!.busy && Date()<end {RunLoop.main.run(until:Date().addingTimeInterval(0.025))}
    let last=e.wins[e.order[3]]!
    precondition(e.pages[s]!.position==page.maxPosition && closeEnough(axRect(last.el)!,baseline[3]))
    var upward=baseline[3]
    upward.origin.y-=45;upward.size.height+=45
    last.move(upward)
    e.handleDrop(last,baseline[3],false)
    let after=e.sheet(display,e.pages[s]!)
    precondition(after.box(3)==upward && after.box(0).height==enlarged.height)
    precondition(after.box(1).height==baseline[1].height && after.box(2).height==baseline[2].height)
    e.resetLayout(s)
    precondition(e.pages[s]?.customized==false && e.pages[s]?.overflow==false && e.panelHidden.isEmpty)
    for (i,id) in e.order.enumerated(){precondition(closeEnough(axRect(e.wins[id]!.el)!,baseline[i]))}
    e.action(27)
    precondition(a.rect.height>initial.height && b.rect==baseline[1].offsetBy(dx:0,dy:a.rect.height-initial.height))
    e.action(10)
    let captureAllowed=e.canCapture
    defer {e.canCapture=captureAllowed}
    e.canCapture=false
    e.layout.invalidate(s);e.tile()
    precondition(e.renderers[s]==nil && e.pages[s]?.count==4)
    a.move(enlarged)
    e.previewResize(a,from:initial,to:a.rect)
    precondition(b.rect.height==baseline[1].height-30)
    e.resizing=nil
    e.handleDrop(a,initial,false)
    precondition(a.rect==enlarged && !e.config(s).cuts.isEmpty)
    for (i,id) in e.order.enumerated() where i>0 {
        let r=axRect(e.wins[id]!.el)!
        precondition(abs(r.height-(baseline[i].height-30))<=1)
        precondition(r.minY==e.wins[e.order[i-1]]!.rect.maxY+10)
    }
    precondition(last.rect.maxY==baseline[3].maxY)
    e.action(10)
    precondition(e.config(s).cuts.isEmpty && e.config(s).limit==4 && e.config(s).gap==10)
    precondition(e.order==savedOrder && e.config(other.id)==untouched)
    for (i,id) in e.order.enumerated(){precondition(closeEnough(axRect(e.wins[id]!.el)!,baseline[i]))}
    e.change(s){$0.style = .grid;$0.ratio=0.6;$0.cuts=["网格4":0.52]}
    e.resetLayout(s)
    precondition(e.config(s).ratio==0.6 && e.config(s).cuts.isEmpty && e.config(s).style == .grid)
    print("Native resize preview, top/bottom handles, fixed sharing and restore passed")
}
