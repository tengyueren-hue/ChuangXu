import Cocoa

func testCapacity(){
    let d27k=CGRect(x:1512,y:-1121,width:1080,height:1889)
    let m27p=CGRect(x:-536,y:-1121,width:2048,height:1121)
    let wide=CGRect(x:0,y:0,width:2560,height:1440)
    let ids:[ID]=[1,2,3,4,5]
    let small=CGSize(width:440,height:300)
    let sizes=[small,CGSize(width:840,height:600),small,small,CGSize(width:1060,height:640)]
    let byID=Dictionary(uniqueKeysWithValues:zip(ids,sizes))
    var rows=Config(style:.rows,limit:4,gap:10)
    rows.scrollPanel=true

    // The first four fit. The hidden fifth sets a higher floor for slot 0,
    // making a four-row cycle exactly one point too tall.
    let sizing=PanelSizing(rows,d27k,sizes)
    precondition(PanelSizing(rows,d27k,Array(sizes.prefix(4))).slots(4) != nil)
    precondition(slotFloors(sizing.minimums,count:4)==[640,600,300,300])
    precondition(!sizing.horizontal && sizing.length==1869 && sizing.slots(4)==nil)
    precondition(sizing.best(4)==[605,640,604])
    var page=WindowPage(ids:ids,first:0,count:3)
    let cap=LayoutCapacity(rows,d27k,ids:ids,sizes:byID,previous:[[1],[2]],page:page)
    precondition(cap.available==[1,2,3] && cap.selected==3 && cap.unit=="行")
    precondition(cap.reason(4)?.contains("1870")==true && cap.reason(3)==nil)
    page.custom=RowTrack(heights:[605,640,604,605,780],area:sizing.length,gap:10)
    let manual=LayoutCapacity(rows,d27k,ids:ids,sizes:byID,page:page)
    precondition(manual.selected==nil && manual.notice?.contains("恢复布局")==true)

    // Axis and cross-axis insets both matter, including exact fits.
    rows.gap=9;rows.top=2;rows.bottom=2
    precondition(LayoutCapacity(rows,d27k,ids:ids,sizes:byID).selected==4)
    rows.top+=1
    precondition(LayoutCapacity(rows,d27k,ids:ids,sizes:byID).selected==3)
    rows.right=3
    let blocked=LayoutCapacity(rows,d27k,ids:ids,sizes:byID)
    precondition(blocked.available.isEmpty && blocked.selected==nil && blocked.reason(1) != nil)

    let three=Array(ids.prefix(3))
    let apps=[CGSize(width:820,height:580),CGSize(width:900,height:600),CGSize(width:626,height:469)]
    let byApp=Dictionary(uniqueKeysWithValues:zip(three,apps))
    var columns=Config(style:.columns,limit:3,gap:8)
    let fixed=fixedTiling(columns,m27p,three,sizes:byApp,previous:nil,active:1)
    precondition(fixed.match?.style == .grid && fixed.groups.count==3 && fixed.extras.isEmpty)
    let fallback=LayoutCapacity(columns,m27p,ids:three,sizes:byApp,previous:fixed.groups,actual:fixed.match?.style)
    precondition(fallback.available==[1,2] && fallback.selected==nil && fallback.style == .grid)
    precondition(fallback.notice?.contains("网格")==true)
    precondition(LayoutCapacity(columns,wide,ids:three,sizes:byApp).selected==3)

    columns.scrollPanel=true
    let panel=LayoutCapacity(columns,m27p,ids:three,sizes:byApp)
    precondition(panel.available==[1,2] && panel.selected==2 && panel.unit=="栏")
    precondition(PanelSizing(columns,m27p,apps).best(3)==[1012,1012])
    precondition(LayoutCapacity(columns,wide,ids:three,sizes:byApp).selected==3)
    precondition(LayoutCapacity(columns,d27k,ids:ids,sizes:byID).unit=="行")
    precondition(!PanelSizing(rows,m27p,sizes).horizontal)
    precondition(PanelSizing(columns,m27p,[CGSize(width:600,height:1106)]).best(1)==nil)

    // An empty or offline screen has no live-window count restriction.
    let empty=LayoutCapacity(columns,m27p,ids:[],sizes:[:],previous:[[1]],actual:.grid)
    precondition(empty.style == .columns && empty.available==[1,2,3,4] && empty.selected==3)
    let stale=LayoutCapacity(columns,m27p,ids:[],sizes:[:],actual:.grid,page:page)
    precondition(stale.selected==3 && stale.notice==nil)
    let target=CGRect(x:800,y:-1113,width:704,height:1105)
    let constrained=CGRect(x:684,y:-1113,width:820,height:1105)
    precondition(confirmedMinimum(small,target:target,actual:constrained,area:columns.area(m27p)).width==820)
    precondition(confirmedMinimum(small,target:target,actual:constrained.offsetBy(dx:35,dy:0),area:columns.area(m27p))==small)
    let compact=LayoutCapacity(columns,CGRect(x:0,y:0,width:1280,height:900),ids:[],sizes:[:])
    precondition(compact.available==[1,2] && compact.selected==2)
    let few=LayoutCapacity(columns,wide,ids:[1,2],sizes:byApp)
    precondition(few.available==[1,2] && few.selected==2 && few.reason(3) != nil)

    let side=Config(style:.side,limit:5)
    let ultra=CGRect(x:0,y:0,width:3440,height:1440)
    let regular=Dictionary(uniqueKeysWithValues:ids.map{($0,small)})
    let five=LayoutCapacity(side,ultra,ids:ids,sizes:regular)
    precondition(five.available==[1,2,3,4,5] && five.selected==5)
    precondition(!LayoutCapacity(side,m27p,ids:ids,sizes:regular).available.contains(5))

    // The tallest app must be promoted to the full-height tile.
    let grid=Config(style:.grid,limit:3)
    let order:[ID]=[3,1,2]
    precondition(layout(grid,m27p,order.map{byApp[$0]!})==nil)
    let rearranged=fixedTiling(grid,m27p,order,sizes:byApp,previous:nil,active:3)
    precondition(rearranged.groups==[[2],[3],[1]] && rearranged.match?.style == .grid)
    precondition(LayoutCapacity(grid,m27p,ids:order,sizes:byApp).selected==3)
    print("Capacity across displays, hidden windows, fallback, insets and reordered grids passed")
}
