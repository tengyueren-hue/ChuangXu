import Foundation
import CoreGraphics

enum Style:String,Codable,CaseIterable {
    case grid="网格", columns="分栏", rows="分行", side="侧栏"
}
struct Config:Codable,Equatable {
    var style=Style.grid, limit=4, gap=8.0, ratio=0.5
    var top=0.0,bottom=0.0,left=0.0,right=0.0
    var stack=true, main=false, swap=true
    // Missing in older preferences. Existing displays continue to tile.
    var autoTile:Bool?
    var tiles:Bool {autoTile != false}
    var scrollPanel:Bool?
    var continuous:Bool?
    var cuts=[String:Double]()
    mutating func copyInsets(_ c:Config){top=c.top;bottom=c.bottom;left=c.left;right=c.right}
    var supportsPanel:Bool {style == .columns || style == .rows}
    func horizontalPanel(on screen:CGRect)->Bool {style == .columns && !usesRows(on:screen)}
    func maxSlots(on screen:CGRect)->Int {
        let r=area(screen)
        return style == .side && (r.width/r.height>=2.1 || r.height>r.width) ? 5:4
    }
    func usesRows(on screen:CGRect)->Bool {
        let r=area(screen)
        return style == .rows || (style == .columns && r.width<r.height)
    }
    func area(_ rect:CGRect)->CGRect {
        let x=min(left,rect.width/4),y=min(top,rect.height/4)
        return CGRect(x:rect.minX+x+gap,y:rect.minY+y+gap,width:rect.width-x-min(right,rect.width/4)-2*gap,height:rect.height-y-min(bottom,rect.height/4)-2*gap)
    }
}
struct Seam {
    let key:String, horizontal:Bool, pos:CGFloat, start:CGFloat, span:CGFloat, region:CGRect
}
struct Plan {
    var boxes=[Int:CGRect](), seams=[Seam]()
}
indirect enum Tree {
    case tile(Int)
    case split(Bool,Double,Tree,Tree)
    static func make(_ c:Config,_ rect:CGRect,_ n:Int)->Tree {
        let wide=rect.width>=rect.height
        func line(_ x:Bool,_ i:Int,_ count:Int,_ first:Double?=nil)->Tree {
            if count==1{return .tile(i)}
            return .split(x,first ?? 1/Double(count),.tile(i),line(x,i+1,count-1))
        }
        if n==1{return .tile(0)}
        switch c.style {
        case .columns:return line(wide,0,n)
        case .rows:return line(false,0,n)
        case .grid where n==4:
            return .split(wide,c.ratio,line(!wide,0,2),line(!wide,2,2))
        case .side where rect.width/rect.height>=2.1 && n>=3:
            return .split(true,0.38,.tile(0),.split(true,0.61,.tile(1),line(false,2,n-2)))
        default:return .split(wide,c.ratio,.tile(0),line(!wide,1,n-1))
        }
    }
    func minimum(_ m:[CGSize],_ gap:CGFloat)->CGSize {
        switch self {
        case .tile(let i):return m[i]
        case let .split(x,_,a,b):
            let l=a.minimum(m,gap),r=b.minimum(m,gap)
            return x ? CGSize(width:l.width+r.width+gap,height:max(l.height,r.height)) : CGSize(width:max(l.width,r.width),height:l.height+r.height+gap)
        }
    }
    func draw(_ rect:CGRect,_ m:[CGSize],_ c:Config,_ key:String,_ p:inout Plan) {
        switch self {
        case .tile(let i):p.boxes[i]=rect
        case let .split(x,f,a,b):
            let l=a.minimum(m,c.gap),r=b.minimum(m,c.gap)
            let span=(x ? rect.width:rect.height)-c.gap, start=x ? rect.minX:rect.minY
            let size=max(x ? l.width:l.height,min(span-(x ? r.width:r.height),(span*(c.cuts[key] ?? f)).rounded()))
            let (first,rest)=rect.divided(atDistance:size,from:x ? .minXEdge:.minYEdge)
            let second=rest.divided(atDistance:c.gap,from:x ? .minXEdge:.minYEdge).remainder
            p.seams.append(Seam(key:key,horizontal:x,pos:start+size+c.gap/2,start:start,span:span,region:rect))
            a.draw(first,m,c,key+"a",&p)
            b.draw(second,m,c,key+"b",&p)
        }
    }
}
func layout(_ c:Config,_ screen:CGRect,_ mins:[CGSize])->Plan? {
    let n=mins.count, r=c.area(screen)
    guard n>0,n<=c.limit,n<=c.maxSlots(on:screen) else{return nil}
    let t=Tree.make(c,r,n),s=t.minimum(mins,c.gap)
    guard s.width<=r.width,s.height<=r.height else{return nil}
    var p=Plan()
    var adjusted=c
    if c.style == .rows || c.style == .columns {
        let vertical=c.usesRows(on:screen)
        let length=vertical ? r.height:r.width
        let constraints=mins.map{vertical ? $0.height:$0.width}
        var key="\(c.style.rawValue)\(n)"
        if !c.cuts.keys.contains(where:{$0.hasPrefix(key)}),
           let sizes=rowHeights(constraints,count:n,area:length,gap:c.gap) {
            var span=length
            for size in sizes.dropLast(){
                adjusted.cuts[key]=size/(span-c.gap)
                key+="b";span-=size+c.gap
            }
        }
    }
    t.draw(r,mins,adjusted,"\(c.style.rawValue)\(n)",&p)
    return p
}

// A drag edits the actual split keys, including when fitTiles chose a
// different style. In a grid the two axes can belong to different groups.
func resizedLayout(_ config:Config, plan:Plan, index:Int, from old:CGRect, to frame:CGRect, minimums:[CGSize])->Config? {
    guard let box=plan.boxes[index],plan.boxes.count==minimums.count else{return nil}
    var result=config
    for x in [true,false] {
        func length(_ size:CGSize)->CGFloat {x ? size.width:size.height}
        func start(_ r:CGRect)->CGFloat {x ? r.minX:r.minY}
        guard abs(length(frame.size)-length(old.size))>1 else{continue}
        // Follow a line through the tile's centre. Each split on it divides
        // off one band from the remaining space, in Tree.draw order.
        let seams=plan.seams.filter{ s in
            guard s.horizontal==x else{return false}
            return x ? (s.region.minY..<s.region.maxY).contains(box.midY)
                     : (s.region.minX..<s.region.maxX).contains(box.midX)
        }
        guard let first=seams.first,let last=seams.last else{continue}
        var sizes=seams.map{$0.pos-$0.start-config.gap/2}
        sizes.append(last.span-sizes.last!)
        func band(_ rect:CGRect)->Int {seams.prefix{$0.pos < (x ? rect.midX:rect.midY)}.count}
        let k=band(box)
        var floors=Array(repeating:CGFloat.zero,count:sizes.count)
        for (i,r) in plan.boxes where first.region.contains(CGPoint(x:r.midX,y:r.midY)) {
            guard minimums.indices.contains(i) else{return nil}
            let j=band(r)
            floors[j]=max(floors[j],length(minimums[i]))
        }
        let delta=max(floors[k],length(frame.size)).rounded()-sizes[k]
        // Keep the stationary edge fixed. At a screen edge all available
        // neighbours are on the other side. A centred drag can touch both.
        let leading=start(old)-start(frame)
        let before:CGFloat=k==0 ? 0 : k==sizes.count-1 ? delta :
            max(min(0,delta),min(max(0,delta),leading.rounded()))
        func share(_ range:Range<Int>,_ amount:CGFloat)->CGFloat {
            // The least flexible neighbours reach their minimum first.
            // Redistribute their unconsumed share among the remaining ones.
            let order=range.sorted{sizes[$0]-floors[$0] < sizes[$1]-floors[$1]}
            var left=amount
            for (offset,i) in order.enumerated() {
                let change=(left/CGFloat(order.count-offset)).rounded()
                let used=min(change,max(0,floor(sizes[i]-floors[i])))
                sizes[i]-=used;left-=used
            }
            return amount-left
        }
        let applied=share(0..<k,before)+share((k+1)..<sizes.count,delta-before)
        guard applied != 0 else{continue}
        sizes[k]+=applied
        var span=first.span
        for (i,seam) in seams.enumerated() {
            guard span>0 else{return nil}
            result.cuts[seam.key]=sizes[i]/span
            span-=sizes[i]+config.gap
        }
    }
    return result==config ? nil:result
}

// Exhaust the feasible arrangements of the visible windows before stacking.
// Keep the requested order wherever possible. The tallest window may need
// the full-height tile even if it was the last one opened.
struct Placement {
    let indices:[Int]
    let style:Style
    let plan:Plan
}
func fitTiles(_ config:Config,_ rect:CGRect,_ sizes:[CGSize])->Placement? {
    guard !sizes.isEmpty,sizes.count<=min(config.limit,5) else{return nil}
    let indices=Array(sizes.indices)
    var choices=[config.style]
    if sizes.count>=3 && config.style != .grid {choices.append(.grid)}
    if sizes.count==3 && config.style != .columns && rect.width>rect.height {choices.append(.columns)}
    for style in choices {
        var c=config;c.style=style
        func attempt(_ order:[Int])->Placement? {
            guard let plan=layout(c,rect,order.map{sizes[$0]}) else{return nil}
            return Placement(indices:order,style:style,plan:plan)
        }
        if let original=attempt(indices){return original}
        if sizes.count<3 || style == .columns || style == .rows {continue}
        let candidates=indices.dropFirst().sorted{
            rect.width>=rect.height ? sizes[$0].height>sizes[$1].height:sizes[$0].width>sizes[$1].width
        }
        for i in candidates {
            let rest=indices.filter{$0 != i}
            if let match=attempt([i]+rest){return match}
            if sizes.count>=4 {
                for j in rest.dropFirst() {
                    if let match=attempt([i,j]+rest.filter{$0 != j}){return match}
                }
            }
        }
    }
    return nil
}

// Reuse the same row heights every N windows. Any N adjacent rows then
// fill the viewport exactly, including the last N at the end of the sheet.
func slotFloors(_ heights:[CGFloat],count:Int)->[CGFloat] {
    precondition(count>0)
    var floors=Array(repeating:CGFloat.zero,count:count)
    for (i,h) in heights.enumerated(){floors[i%count]=max(floors[i%count],ceil(h))}
    return floors
}
func rowHeights(_ heights:[CGFloat], count:Int, area:CGFloat, gap:CGFloat)->[CGFloat]? {
    guard count>0,heights.count>=count else{return nil}
    let floors=slotFloors(heights,count:count)
    var remaining=area-CGFloat(count-1)*gap
    guard floors.reduce(0,+)<=remaining else{return nil}
    var result=floors
    var slots=Array(floors.indices)
    while !slots.isEmpty {
        let average=remaining/CGFloat(slots.count)
        if let k=slots.firstIndex(where:{floors[$0]>average}) {
            remaining-=floors[slots.remove(at:k)]
        } else {
            for (j,i) in slots.enumerated(){
                result[i]=(average*CGFloat(j+1)).rounded()-(average*CGFloat(j)).rounded()
            }
            break
        }
    }
    return result
}

// Only a repeated, stable refusal to shrink a tile is evidence of a minimum.
// A full-width or full-height frame may still be the old maximized window.
func confirmedMinimum(_ floor:CGSize, target:CGRect, actual:CGRect, area:CGRect)->CGSize {
    // macOS can preserve the trailing edge when an app refuses to shrink.
    guard abs(actual.minX-target.minX)<3 || abs(actual.maxX-target.maxX)<3,
          abs(actual.minY-target.minY)<3 || abs(actual.maxY-target.maxY)<3 else{return floor}
    var result=floor
    if actual.width>target.width+2 && actual.width<area.width-1 {
        result.width=max(result.width,actual.width)
    }
    if actual.height>target.height+2 && actual.height<area.height-1 {
        result.height=max(result.height,actual.height)
    }
    return result
}
