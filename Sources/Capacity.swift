import Cocoa

// Use the very same order, stack preferences and fallback rules for a trial
// layout and for the subsequent native placement. Trials never touch AX.
func fixedTiling(_ c:Config,_ screen:CGRect,_ ids:[ID],sizes:[ID:CGSize],previous:[[ID]]?,active:ID)
    -> (groups:[[ID]],extras:[ID],match:Placement?) {
    var buckets=[[ID]](),extras=[ID]()
    func fit(_ rows:[[ID]])->Placement? {
        let mins=rows.map{g in g.map{sizes[$0]!}.reduce(CGSize.zero){CGSize(width:max($0.width,$1.width),height:max($0.height,$1.height))}}
        return fitTiles(c,screen,mins)
    }
    // Solve all visible slots together. A pair of full-width rows may
    // fail even though all three windows fit a primary + two side tiles.
    var count=min(ids.count,c.limit)
    while count>0 {
        let rows=ids.prefix(count).map{[$0]}
        if let match=fit(rows) {buckets=match.indices.map{rows[$0]};break}
        count-=1
    }
    for i in ids.dropFirst(count) {
        let expanded=buckets+[[i]]
        if let match=fit(expanded) {buckets=match.indices.map{expanded[$0]};continue}
        var placed=false
        if c.stack {
            var indices=Array(buckets.indices.reversed())
            if !c.main,let k=indices.first(where:{previous?[$0,safe:true]?.contains(i)==true}) ?? indices.first(where:{buckets[$0].contains(active)}) {indices.removeAll{$0==k};indices.insert(k,at:0)}
            for k in indices {
                var test=buckets;test[k].append(i)
                if let match=fit(test) {buckets=match.indices.map{test[$0]};placed=true;break}
            }
        }
        if !placed {extras.append(i)}
    }
    let match=fit(buckets)
    return (buckets,extras,match)
}

// Both the picker and the scrolling layout need to fit *every* viewport,
// including windows outside the current screen and the last, incomplete cycle.
struct PanelSizing {
    let horizontal:Bool
    let minimums:[CGFloat]
    let length:CGFloat
    let gap:CGFloat
    let crossFits:Bool

    init(_ c:Config,_ screen:CGRect,_ sizes:[CGSize]) {
        let x=c.horizontalPanel(on:screen),area=c.area(screen)
        horizontal=x;gap=c.gap;length=x ? area.width:area.height
        minimums=sizes.map{x ? $0.width:$0.height}
        crossFits=sizes.allSatisfy{x ? $0.height<=area.height:$0.width<=area.width}
    }
    func slots(_ count:Int)->[CGFloat]? {
        guard crossFits else{return nil}
        return rowHeights(minimums,count:count,area:length,gap:gap)
    }
    func best(_ limit:Int)->[CGFloat]? {
        for n in stride(from:min(4,limit,minimums.count),through:1,by:-1) {
            if let values=slots(n) {return values}
        }
        return nil
    }
    func shortage(_ n:Int)->String? {
        let unit=horizontal ? "栏":"行",axis=horizontal ? "宽":"高"
        guard crossFits else{return horizontal ? "有窗口的最小高度超出可用区域":"有窗口的最小宽度超出可用区域"}
        let need=slotFloors(minimums,count:n).reduce(0,+)+CGFloat(n-1)*gap
        guard need>length else{return nil}
        return "\(n) \(unit)至少需 \(Int(ceil(need))) pt \(axis)，可用 \(Int(length)) pt"
    }
}

struct LayoutCapacity {
    let style:Style
    let unit:String
    let selected:Int?
    let available:Set<Int>
    let notice:String?
    private let reasons:[Int:String]
    func reason(_ n:Int)->String? {reasons[n]}

    init(_ c:Config,_ screen:CGRect,ids:[ID],sizes:[ID:CGSize],previous:[[ID]]?=nil,
         active:ID=0,actual:Style?=nil,page:WindowPage?=nil) {
        let live = !ids.isEmpty
        let panel=c.supportsPanel && c.scrollPanel==true
        let sizing=PanelSizing(c,screen,ids.map{sizes[$0]!})
        let label=c.supportsPanel ? (sizing.horizontal ? "栏":"行"):"个"
        let maxSlots=c.maxSlots(on:screen)
        let all=Set(1...maxSlots)
        var disabled=[Int:String]()
        // An empty or disconnected display can still be configured in advance.
        for n in 1...maxSlots {
            var trial=c;trial.limit=n
            let explanation="当前窗口的最小尺寸放不下 \(n) \(label)\(label=="个" ? "区块":"")"
            if !live {
                if layout(trial,screen,Array(repeating:CGSize(width:440,height:300),count:n))==nil {
                    disabled[n]="可用区域放不下 \(n) \(label)"
                }
            } else if n>ids.count {
                disabled[n]="本屏只有 \(ids.count) 个平铺窗口"
            } else if panel {
                if sizing.slots(n)==nil {disabled[n]=sizing.shortage(n) ?? explanation}
            } else {
                let result=fixedTiling(trial,screen,ids,sizes:sizes,previous:previous,active:active)
                if result.groups.count != n || result.match?.style != trial.style {
                    let first=PanelSizing(c,screen,ids.prefix(n).map{sizes[$0]!})
                    disabled[n]=(c.supportsPanel ? first.shortage(n):nil) ?? explanation
                }
            }
        }
        let possible=all.subtracting(disabled.keys)
        let current=live && panel ? page:nil
        let applied=live ? (current?.count ?? previous?.count):nil
        let count=applied ?? possible.filter{$0<=c.limit}.max()
        let style=live ? actual ?? c.style:c.style
        self.style=style;unit=label;available=possible;reasons=disabled
        selected=style==c.style && current?.customized != true ? count.flatMap{possible.contains($0) ? $0:nil}:nil
        let why=disabled[c.limit] ?? "当前无法使用 \(c.limit) \(label)"
        if style != c.style {
            notice="\(why)，暂用\(style.rawValue)显示 \(applied ?? 0) 个区块。"
        } else if let current,current.customized {
            notice="已手调\(sizing.horizontal ? "栏宽":"行高")，点「恢复布局」可按 \(current.count) \(label)重排。"
        } else if let count,count>0,count != c.limit {
            notice="\(why)，\(live ? "当前":"预览") \(count) \(label)。"
        } else if possible.isEmpty || count==0 {
            notice="\(disabled[1] ?? why)，请减小间距或调整显示设置。"
        } else if let blocked=disabled.keys.filter({$0<=ids.count || !live}).min(),let reason=disabled[blocked] {
            notice=reason+"。"
        } else if live && ids.count<maxSlots {
            notice="本屏有 \(ids.count) 个平铺窗口，增加窗口后可选更多数量。"
        } else {notice=nil}
    }
}

extension Engine {
    func managedWindow(_ id:ID)->Win? {
        guard let w=wins[id],config(w.screen).tiles,!ignored(w),!floating.contains(id),
              clean[w.screen]?.contains(id) ?? true else{return nil}
        return w
    }

    func selectCount(_ n:Int,on d:Monitor) {
        guard capacity(d).available.contains(n) else{NSSound.beep();return}
        rowSizes[d.id]=nil
        change(d.id){$0.limit=n}
    }

    func selectStyle(_ style:Style,on d:Monitor) {
        var trial=config(d.id)
        trial.style=style
        trial.limit=min(trial.limit,trial.maxSlots(on:d.visible))
        // Explicitly requesting columns from a fallback grid must actually
        // switch to columns. Leave stored limits alone for transient changes.
        if trial.scrollPanel != true || !trial.supportsPanel {
            let options=capacity(d,trial:trial)
            let windows=order.filter{managedWindow($0)?.screen==d.id}.count
            if let fit=options.available.filter({$0<=trial.limit}).max(),
               fit<min(trial.limit,windows) {trial.limit=fit}
        }
        change(d.id){$0=trial}
    }

    func capacity(_ d:Monitor,trial:Config?=nil)->LayoutCapacity {
        let s=d.id,live=enabled && screens.contains{$0.id==s}
        let ids=live ? order.filter{managedWindow($0)?.screen==s}:[]
        let sizes=Dictionary(uniqueKeysWithValues:ids.map{($0,size($0))})
        return LayoutCapacity(trial ?? config(s),d.visible,ids:ids,sizes:sizes,previous:groups[s],
                              active:active,actual:trial==nil ? actualStyle[s]:nil,page:trial==nil ? pages[s]:nil)
    }
}
