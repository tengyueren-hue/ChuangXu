import Cocoa

func testHorizontalSheet() {
    let area=CGRect(x:-2056,y:-1113,width:2032,height:1105)
    let gap:CGFloat=8
    var page=WindowPage(ids:[1,2,3,4],first:0,count:2)
    page.horizontal=true
    let strip=Sheet(area:area,page:page,gap:gap)
    precondition(strip.stripSize==CGSize(width:4080,height:area.height))
    precondition(strip.translation(for:510.25)==CGPoint(x:-510.25,y:0))
    precondition(strip.slices==[0,1] && strip.whole==[0,1])
    precondition(strip.box(0)==CGRect(origin:area.origin,size:CGSize(width:1012,height:area.height)))
    precondition(strip.home(3)==strip.box(1))

    let half=strip.at(0.5)
    precondition(half.slices==[0,1,2] && half.whole==[1])
    precondition(half.box(0).intersection(area).width==502 && half.box(2).intersection(area).width==502)
    precondition(half.aligned(0)==0 && half.aligned(1)==0.5 && half.aligned(2)==1)
    precondition(half.at(half.aligned(3)).whole==[2,3])
    let end=half.at(10)
    precondition(end.box(3).maxX==area.maxX && end.home(0)==strip.box(0))
    precondition(end.at(-1).box(0)==strip.box(0))
    // Exact contact at either edge must not produce zero-width clipping panels.
    precondition(strip.at(strip.position(at:1012)).slices==[1,2])
    precondition(strip.at(1).slices==[1,2])

    page.heights=[864,1160]
    let unequal=Sheet(area:area,page:page,gap:gap)
    precondition(unequal.distance(1)==872 && unequal.distance(2)==2040)
    precondition(unequal.at(1).box(2).maxX==area.maxX)
    page.custom=RowTrack(heights:[850,775,721,984],area:area.width,gap:gap)
    let resized=Sheet(area:area,page:page,gap:gap)
    precondition(resized.limit>1 && resized.limit<2)
    precondition(resized.at(resized.limit).whole==[2,3])
    for doc in [strip,unequal,resized] {
        for step in 0...100 {
            let offset=doc.track.travel*CGFloat(step)/100
            let frame=doc.at(doc.position(at:offset))
            precondition(abs(frame.distance(frame.page.position)-offset)<0.00001)
            for i in page.ids.indices {
                let r=frame.box(i)
                // A half-point can round either way after conversion to and from the track.
                precondition(abs(r.minX-doc.box(i).minX+offset)<=0.500001)
                precondition(r.minY==area.minY && r.height==area.height)
                precondition(area.contains(frame.home(i)) && frame.home(i).size==r.size)
                if i>0 {precondition(r.minX-frame.box(i-1).maxX==gap)}
                precondition(frame.at(frame.aligned(i)).whole.contains(i))
            }
        }
        precondition(doc.at(doc.limit).box(3).maxX==area.maxX)
    }
    let oddArea=CGRect(x:8,y:40,width:2031,height:1000)
    var three=WindowPage(ids:[1,2,3,4,5],first:0,count:3)
    three.horizontal=true
    let thirds=Sheet(area:oddArea,page:three,gap:gap)
    precondition(thirds.at(1).whole==[1,2,3])
    precondition(thirds.at(2).box(4).maxX==oddArea.maxX)
    three.horizontal=false
    let vertical=Sheet(area:oddArea,page:three,gap:gap)
    precondition(vertical.at(1).whole==[1,2,3])
    precondition(vertical.at(2).box(4).maxY==oddArea.maxY)
    precondition(vertical.translation(for:100.25)==CGPoint(x:0,y:-100.25))
    print("Horizontal strip, clipped edges, unequal widths and exact end stop passed")
}
