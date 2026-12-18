import Cocoa

func testHorizontalResize(){
    let visible=CGRect(x:-536,y:-1121,width:2048,height:1121)
    let minimums=[CGSize(width:440,height:300),CGSize(width:760,height:360)]
    for gap:CGFloat in [0,2,8,16] {
        let area=visible.insetBy(dx:gap,dy:gap)
        var page=WindowPage(ids:[1,2],first:0,count:2)
        let vertical=page.railFrame(in:visible,gap:gap)
        page.horizontal=true
        let rail=page.railFrame(in:visible,gap:gap)
        precondition(visible.contains(rail) && rail.midX==visible.midX && rail.maxY==visible.maxY)
        precondition(rail.width==220 && rail.height==min(12,max(8,gap)))
        precondition(vertical.maxX==visible.maxX && vertical.midY==visible.midY)
        precondition(vertical.height==rail.width && vertical.width==rail.height)

        let original=Sheet(area:area,page:page,gap:gap)
        var sizes=[ID:CGFloat]()
        func resize(_ index:Int,_ from:CGRect,_ to:CGRect) -> Sheet {
            page.resize(index,from:from,to:to,minimums:minimums,area:area,gap:gap,sizes:&sizes)
            return Sheet(area:area,page:page,gap:gap)
        }
        let left=original.box(0),right=original.box(1)
        // A purely vertical drag must not create a width override.
        _=resize(0,left,left.insetBy(dx:0,dy:30))
        precondition(sizes.isEmpty && !page.overflow)
        var wider=left
        wider.size.width+=288
        let first=resize(0,left,wider)
        precondition(first.box(0)==wider && first.box(1)==right.offsetBy(dx:288,dy:0))
        precondition(first.track.travel==288 && page.overflow && sizes[1]==wider.width)

        // Enlarging the last column from the left pins its right edge.
        page.seek(page.maxPosition)
        var leading=right
        leading.origin.x-=220;leading.size.width+=220
        let last=resize(1,right,leading)
        precondition(last.box(1)==leading && last.box(0).width==wider.width)
        precondition(last.track.travel==508 && abs(page.railStart+page.railLength-1)<0.00001)

        var narrow=leading
        narrow.size.width=470
        let limited=resize(1,leading,narrow)
        precondition(limited.box(1).width==minimums[1].width && limited.box(0).width==wider.width)
        var huge=limited.box(1)
        huge.size.width=area.width+100
        let full=resize(1,limited.box(1),huge)
        precondition(full.box(1)==area && sizes[2]==area.width)
    }
    print("Column resize, left and right anchors, constrained widths and rail placement passed")
}
