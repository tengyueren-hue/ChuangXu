import CoreGraphics

func testFixedResize() {
    let portrait=CGRect(x:1512,y:-1152,width:1080,height:2050)
    let landscape=CGRect(x:-530,y:-1230,width:2030,height:1230)
    let minimum=CGSize(width:440,height:300)
    let four=Array(repeating:minimum,count:4)
    let rows=Config(style:.rows,limit:4,gap:10)
    func heights(_ index:Int,_ leading:CGFloat,_ trailing:CGFloat,_ floors:[CGSize]=four)->[CGFloat] {
        let plan=layout(rows,portrait,floors)!
        let original=plan.boxes[index]!
        var moved=original
        moved.origin.y-=leading;moved.size.height+=leading+trailing
        let updated=resizedLayout(rows,plan:plan,index:index,from:original,to:moved,minimums:floors)!
        let p=layout(updated,portrait,floors)!
        let boxes=(0..<4).map{p.boxes[$0]!}
        precondition(boxes.first!.minY==rows.area(portrait).minY && boxes.last!.maxY==rows.area(portrait).maxY)
        for i in 1..<4 {precondition(boxes[i].minY==boxes[i-1].maxY+rows.gap)}
        return boxes.map(\.height)
    }
    precondition(heights(0,0,120)==[620,460,460,460])
    precondition(heights(3,120,0)==[460,460,460,620])
    precondition(heights(1,60,0)==[440,560,500,500])
    precondition(heights(1,0,60)==[500,560,470,470])
    precondition(heights(1,30,30)==[470,560,485,485])
    precondition(heights(3,0,-90)==[530,530,530,410])
    var floors=four;floors[1].height=490
    precondition(heights(0,0,120,floors)==[620,490,445,445])
    precondition(heights(0,0,950,floors)==[910,490,300,300])

    let grid=Config(style:.grid,limit:4,gap:10)
    let plan=layout(grid,landscape,four)!
    let original=plan.boxes[0]!
    var moved=original
    moved.size.width+=180;moved.size.height+=80
    let resized=resizedLayout(grid,plan:plan,index:0,from:original,to:moved,minimums:four)!
    let adjusted=layout(resized,landscape,four)!
    precondition(adjusted.boxes[0]==moved && adjusted.boxes[1]!.size==CGSize(width:1180,height:520))
    for i in [2,3] {precondition(adjusted.boxes[i]!.size==CGSize(width:820,height:600))}
    precondition(resizedLayout(grid,plan:plan,index:0,from:original,to:original.offsetBy(dx:50,dy:90),minimums:four)==nil)

    let side=Config(style:.side,limit:4,gap:10)
    let sidebar=layout(side,landscape,four)!
    let last=sidebar.boxes[3]!
    var taller=last
    taller.origin.y-=90;taller.size.height+=90
    let changed=resizedLayout(side,plan:sidebar,index:3,from:last,to:taller,minimums:four)!
    let sidePlan=layout(changed,landscape,four)!
    precondition(sidePlan.boxes[3]==taller && sidePlan.boxes[0]==sidebar.boxes[0])
    precondition(sidePlan.boxes[1]!.height==sidebar.boxes[1]!.height-45)

    let columns=Config(style:.columns,limit:3,gap:10)
    let three=Array(four.prefix(3))
    let line=layout(columns,landscape,three)!
    let middle=line.boxes[1]!
    var expanded=middle
    expanded.origin.x-=75;expanded.size.width+=75
    let split=resizedLayout(columns,plan:line,index:1,from:middle,to:expanded,minimums:three)!
    let cols=layout(split,landscape,three)!
    precondition(cols.boxes[1]==expanded && cols.boxes[2]==line.boxes[2])
    precondition(cols.boxes[0]!.width==line.boxes[0]!.width-75)

    // A fallback grid edits its own split without changing the selected columns.
    let wide=Array(repeating:CGSize(width:760,height:300),count:3)
    let fallback=fitTiles(columns,landscape,wide)!
    let left=fallback.plan.boxes[0]!
    var wider=left;wider.size.width+=100
    let edit=resizedLayout(columns,plan:fallback.plan,index:0,from:left,to:wider,minimums:wide)!
    precondition(fallback.style == .grid && edit.style == .columns && edit.ratio==columns.ratio)
    precondition(fitTiles(edit,landscape,wide)!.plan.boxes[0]==wider)
    print("Fixed resize across rows, columns, grid, sidebar, minimums and fallback passed")
}
