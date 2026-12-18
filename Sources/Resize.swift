import Cocoa

extension WindowPage {
    private func length(_ size:CGSize)->CGFloat {horizontal ? size.width:size.height}
    private func start(_ rect:CGRect)->CGFloat {horizontal ? rect.minX:rect.minY}

    mutating func applyHeights(_ overrides:[ID:CGFloat],minimums:[CGFloat],area:CGRect,gap:CGFloat){
        guard ids.contains(where:{overrides[$0] != nil}) else{custom=nil;return}
        let span=length(area.size)
        var values=defaultHeights(in:span,gap:gap)
        for i in ids.indices {
            if let requested=overrides[ids[i]] {
                values[i]=min(span,max(ceil(minimums[i]),requested.rounded()))
            }
        }
        custom=RowTrack(heights:values,area:span,gap:gap)
    }

    // The leading edge is the left edge for columns and the top for rows.
    // Only scroll as far as needed to keep the dragged window interactive.
    mutating func anchor(_ index:Int,top:CGFloat,area:CGRect) {
        guard let custom else{return}
        let extent=custom.starts[index+1]-custom.starts[index]-custom.gap
        let offset=min(max(0,(top-start(area)).rounded()),length(area.size)-extent)
        seek(custom.position(at:custom.starts[index]-offset))
    }

    mutating func resize(_ index:Int,from old:CGRect,to frame:CGRect,minimums:[CGSize],
                         area:CGRect,gap:CGFloat,sizes:inout [ID:CGFloat]){
        let floors=minimums.map(length)
        let requested=length(frame.size)
        if abs(requested-length(old.size))>1 {
            sizes[ids[index]]=min(length(area.size),max(ceil(floors[index]),requested.rounded()))
        }
        applyHeights(sizes,minimums:floors,area:area,gap:gap)
        anchor(index,top:start(frame),area:area)
    }
}

extension Engine {
    func resetLayout(_ s:String){
        rowSizes[s]=nil
        if let page=pages[s],page.ids.contains(active),panelHidden[active]==nil {requestedRow[s]=active}
        for w in wins.values where w.screen==s && panelHidden[w.id]==nil && config(s).tiles {
            if let r=axRect(w.el) {w.rect=r}
        }
        // Preserve the selected main-window ratio, style, count and insets.
        var c=config(s);c.cuts.removeAll()
        prefs.screens[s]=c
        zoom[s]=nil;discardSheet(s);layout.invalidate(s);tile()
    }

    // The macOS resize handle extends several points beyond the visible frame.
    func resizeCandidate(at point:CGPoint,in list:[(ID,pid_t,CGRect)])->ID? {
        for (id,_,r) in list {
            if r.contains(point) {return id}
            if r.insetBy(dx:-5,dy:-5).contains(point),let w=wins[id],
               config(w.screen).tiles,panelHidden[id]==nil,!floating.contains(id),!ignored(w) {return id}
        }
        return nil
    }

    func previewResize(_ w:Win,from old:CGRect,to r:CGRect){
        guard resizing==w.id || abs(old.height-r.height)>1 || abs(old.width-r.width)>1 else{return}
        // Moving a title bar between displays can also resize a window.
        // During edge resizing at least one edge on each axis stays fixed.
        guard resizing==w.id ||
            (min(abs(old.minX-r.minX),abs(old.maxX-r.maxX))<3 &&
             min(abs(old.minY-r.minY),abs(old.maxY-r.maxY))<3) else{return}
        if applyResize(w,from:old,to:r,preview:true) {
            if resizing==nil {overlays.bar.clear()}
            resizing=w.id
        }
    }

    // Live previews never write preferences or push a frame back to the
    // window under the pointer. Recompute from the initial plan each time.
    @discardableResult
    func applyResize(_ w:Win,from old:CGRect,to frame:CGRect,preview:Bool)->Bool {
        let s=w.screen,c=config(s)
        guard c.tiles,!ignored(w),!floating.contains(w.id),zoom[s]==nil,
              let d=screens.first(where:{$0.id==s}),let rows=groups[s],
              let k=rows.firstIndex(where:{$0.contains(w.id)}),let plan=plans[s],
              renderers[s]?.busy != true else{return false}
        if continuousRows(s),var page=pages[s],let index=page.ids.firstIndex(of:w.id) {
            let area=c.area(d.visible)
            var sizes=rowSizes[s] ?? [:]
            page.resize(index,from:old,to:frame,minimums:page.ids.map(size),area:area,gap:c.gap,sizes:&sizes)
            if preview {
                let doc=sheet(d,page)
                for i in doc.whole where i != index {
                    let id=page.ids[i]
                    if panelHidden[id]==nil {wins[id]?.move(doc.box(i))}
                }
                if let renderer=renderers[s] {
                    if renderer.frames.isEmpty {renderer.sample(self,doc)}
                    renderer.showSlices(self,d,doc,preview:true)
                }
            } else {
                rowSizes[s]=sizes;pages[s]=page
                layout.invalidate(s);tile()
                renderers[s]?.refreshAfterInteraction(self)
            }
            return true
        }
        let minimums=rows.map{group in
            group.map(size).reduce(CGSize.zero){CGSize(width:max($0.width,$1.width),height:max($0.height,$1.height))}
        }
        let edited=resizedLayout(c,plan:plan,index:k,from:old,to:frame,minimums:minimums) ?? c
        if preview {
            var actual=edited
            actual.style=actualStyle[s] ?? c.style
            guard let next=layoutPlan(actual,d.visible,minimums) else{return false}
            for (i,group) in rows.enumerated() {
                guard let box=next.boxes[i] else{continue}
                for id in group where id != w.id {wins[id]?.move(box)}
            }
        } else {
            if c != edited {prefs.screens[s]=edited}
            layout.invalidate(s);tile()
        }
        return true
    }
}

// The engine also has a property named layout.
private func layoutPlan(_ config:Config,_ display:CGRect,_ sizes:[CGSize])->Plan? {
    layout(config,display,sizes)
}
