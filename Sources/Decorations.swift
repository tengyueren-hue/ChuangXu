import Cocoa

extension WindowPage {
    func railFrame(in visible:CGRect,gap:CGFloat)->CGRect {
        // Preserve a usable drag target even when window gaps are disabled.
        let thickness=min(12,max(8,gap))
        if horizontal {
            let length=min(220,visible.width)
            return CGRect(x:visible.midX-length/2,y:visible.maxY-thickness,width:length,height:thickness)
        }
        let length=min(220,visible.height)
        return CGRect(x:visible.maxX-thickness,y:visible.midY-length/2,width:thickness,height:length)
    }
}

final class Decorations:NSObject {
    enum Key:Hashable {
        case rail(String), backdrop(String), shade(ID), border(ID)
    }
    private(set) var panels=[Key:NSPanel]()
    private var used=Set<Key>()
    let bar=WindowBar()
    func clear(){
        panels.values.forEach{$0.orderOut(nil)}
        panels.removeAll();used.removeAll();bar.clear()
    }
    private func panel(_ key:Key,_ r:CGRect,_ level:NSWindow.Level = .floating)->NSPanel {
        used.insert(key)
        let frame=flip(r)
        if let p=panels[key] {
            if p.frame != frame {p.setFrame(frame,display:true)}
            return p
        }
        let p=NSPanel(contentRect:frame,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        p.isOpaque=false;p.backgroundColor = .clear;p.level=level;p.ignoresMouseEvents=true;p.hidesOnDeactivate=false;p.hasShadow=false
        p.animationBehavior = .none
        p.collectionBehavior=[.transient,.ignoresCycle];panels[key]=p;return p
    }
    func update(_ e:Engine){
        guard e.enabled else{clear();return}
        used.removeAll(keepingCapacity:true)
        CATransaction.begin();CATransaction.setDisableActions(true)
        defer {
            for key in Set(panels.keys).subtracting(used) {panels.removeValue(forKey:key)?.orderOut(nil)}
            CATransaction.commit()
        }
        bar.update(e)
        for d in e.screens where e.config(d.id).tiles {
            if let page=e.pages[d.id],page.overflow,e.zoom[d.id]==nil {
                let rail=panel(.rail(d.id),page.railFrame(in:d.visible,gap:e.config(d.id).gap))
                let view=rail.contentView as? PageRail ?? PageRail()
                if rail.contentView !== view {
                    view.screenID=d.id;rail.contentView=view;rail.ignoresMouseEvents=false
                }
                if e.renderers[d.id]?.moving != true || view.state==nil {
                    view.state=page;view.needsDisplay=true
                    view.toolTip=(page.horizontal ? "左右滑动查看窗口":"上滑查看后续窗口，下滑返回")+" · "+page.label
                }
                e.renderers[d.id]?.rail=view
                if !rail.isVisible {rail.orderFrontRegardless()}
            }
            if e.renderers[d.id]?.busy == true {continue}
            if let ids=e.clean[d.id],let top=onscreen().last(where:{ids.contains($0.0)}) {
                let p=panel(.backdrop(d.id),d.visible,.normal);p.backgroundColor=e.prefs.background
                p.order(.below,relativeTo:Int(top.0))
            }
            for g in e.groups[d.id] ?? [] {
                guard let id=g.first,let w=e.wins[id] else{continue}
                let r=w.rect
                if let zoom=e.zoom[d.id],zoom != id {continue}
                let current=id==e.active
                if !current && e.prefs.dim {
                    let p=panel(.shade(id),r,.normal);p.backgroundColor=NSColor.black.withAlphaComponent(e.prefs.shade ?? 0.36)
                    p.order(.above,relativeTo:Int(id))
                }
                if e.prefs.border && (current || e.prefs.highlight=="全部窗口") {
                    let glow=e.prefs.highlight=="光晕"
                    let width=e.prefs.lineWidth ?? 2
                    let pad=glow ? 18:width
                    let p=panel(.border(id),r.insetBy(dx:-pad,dy:-pad),.normal)
                    p.contentView?.wantsLayer=true
                    guard let root=p.contentView?.layer else{continue}
                    let layer=root.sublayers?.first(where:{$0.name=="outline"}) ?? CALayer()
                    if layer.superlayer==nil {layer.name="outline";root.addSublayer(layer)}
                    layer.frame=CGRect(origin:.zero,size:p.frame.size).insetBy(dx:pad-width,dy:pad-width)
                    layer.cornerRadius=12+width
                    let color=e.prefs.accent.withAlphaComponent(current ? 1:0.50)
                    layer.borderColor=color.cgColor;layer.borderWidth=width
                    if glow {layer.shadowColor=color.cgColor;layer.shadowOpacity=1;layer.shadowRadius=7;layer.shadowOffset = .zero}
                    else {layer.shadowOpacity=0}
                    p.order(.above,relativeTo:Int(id))
                }
            }
        }
    }
}

final class DropHint {
    private var overlay:NSPanel?
    func clear(){overlay?.orderOut(nil);overlay=nil}
    func show(_ rect:CGRect){
        let frame=flip(rect.insetBy(dx:3,dy:3))
        if let p=overlay {if p.frame != frame {p.setFrame(frame,display:true)};return}
        let p=NSPanel(contentRect:frame,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        p.isOpaque=false;p.backgroundColor = .clear;p.hasShadow=false;p.hidesOnDeactivate=false
        p.level = .floating;p.ignoresMouseEvents=true;p.animationBehavior = .none
        let label=NSTextField(labelWithString:"⇅   松开交换")
        label.font = .boldSystemFont(ofSize:15);label.textColor = .white;label.alignment = .center
        label.frame=CGRect(x:frame.width/2-65,y:frame.height/2-13,width:130,height:26)
        label.autoresizingMask=[.minXMargin,.maxXMargin,.minYMargin,.maxYMargin]
        label.wantsLayer=true;label.layer?.backgroundColor=NSColor.controlAccentColor.cgColor;label.layer?.cornerRadius=8
        let v=p.contentView!;v.wantsLayer=true
        v.layer?.backgroundColor=NSColor.controlAccentColor.withAlphaComponent(0.14).cgColor
        v.layer?.cornerRadius=12;v.layer?.borderWidth=3;v.layer?.borderColor=NSColor.controlAccentColor.cgColor
        v.addSubview(label)
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let fade=CABasicAnimation(keyPath:"opacity")
            fade.fromValue=0.3;fade.toValue=1;fade.duration=0.085
            v.layer?.add(fade,forKey:"hint")
        }
        p.orderFrontRegardless();overlay=p
    }
}
