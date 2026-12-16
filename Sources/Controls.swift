import SwiftUI
import Carbon

struct SectionCard<Content:View>:View {
    let title:String
    var content:Content
    init(_ title:String="",@ViewBuilder _ body:()->Content){self.title=title;content=body()}
    var body:some View {
        VStack(alignment:.leading,spacing:9){
            if !title.isEmpty {Text(title).font(.headline)}
            VStack(alignment:.leading,spacing:14){content}
                .frame(maxWidth:.infinity,alignment:.leading).padding(16)
                .background(.background,in:RoundedRectangle(cornerRadius:13))
                .overlay(RoundedRectangle(cornerRadius:13).stroke(.primary.opacity(0.075)))
        }
    }
}
struct LayoutSymbol:View {
    var config:Config
    let number:Int
    let vertical:Bool
    var body:some View {
        Canvas{ctx,size in
            let rect=CGRect(x:0,y:0,width:vertical ? 900:1600,height:vertical ? 1600:900)
            var c=config
            c.gap=0;c.top=0;c.bottom=0;c.left=0;c.right=0;c.limit=number;c.cuts=[:]
            let plan=layout(c,rect,Array(repeating:CGSize.zero,count:number))
            for r in plan?.boxes.values.map({$0}) ?? [] {
                let box=r.applying(.init(scaleX:size.width/rect.width,y:size.height/rect.height)).insetBy(dx:1.2,dy:1.2)
                ctx.fill(Path(roundedRect:box,cornerRadius:2),with:.foreground)
            }
        }
    }
}
struct ChoiceTile:View {
    let name:String
    let selected:Bool
    let config:Config
    let n:Int
    let portrait:Bool
    let small:Bool
    let action:()->Void
    @ViewState var hot=false
    var body:some View {
        Button(action:action){
            VStack(spacing:6){
                LayoutSymbol(config:config,number:n,vertical:portrait)
                    .frame(width:small ? 31:51,height:small ? 21:34)
                Text(name).font(small ? .caption:.callout).fontWeight(selected ? .semibold:.medium)
            }.foregroundStyle(selected ? Color.accentColor:Color.primary.opacity(0.74))
            .frame(maxWidth:.infinity).frame(height:small ? 56:78)
            .background(selected ? Color.accentColor.opacity(0.10):Color.primary.opacity(hot ? 0.095:0.038),in:RoundedRectangle(cornerRadius:10))
            .overlay(RoundedRectangle(cornerRadius:10).stroke(selected ? Color.accentColor:.clear,lineWidth:1.5))
            .contentShape(Rectangle())
        }.buttonStyle(.plain).onHover{hot=$0}.accessibilityAddTraits(selected ? .isSelected:[])
    }
}
struct SidebarRow:View {
    var item:(String,String,Color,String)
    var selected:Bool
    var action:()->Void
    @ViewState var hot=false
    var body:some View {
        Button(action:action){
            HStack(spacing:10){
                Image(systemName:item.1).font(.system(size:12,weight:.semibold))
                    .foregroundStyle(.white).frame(width:24,height:24).background(item.2.gradient,in:RoundedRectangle(cornerRadius:6))
                Text(item.0).font(.system(size:13,weight:selected ? .semibold:.regular))
                Spacer()
            }.padding(.horizontal,9).frame(height:36)
            .background(Color.primary.opacity(selected ? 0.105:hot ? 0.05:0),in:RoundedRectangle(cornerRadius:9))
            .contentShape(Rectangle())
        }.buttonStyle(.plain).onHover{hot=$0}.accessibilityAddTraits(selected ? .isSelected:[])
    }
}
struct ShortcutEditor:View {
    @ObservedObject var e=Engine.shared
    let index:Int
    var recording:Bool {e.recording==index}
    var body:some View {
        HStack {
            Text(Hotkeys.labels[index])
            Spacer()
            if recording && !e.keyWarning.isEmpty {Text(e.keyWarning).foregroundStyle(.orange).font(.caption)}
            if e.prefs.keyOverrides?[index] != nil {
                Button{e.prefs.keyOverrides?[index]=nil;Hotkeys.install()}label:{Image(systemName:"arrow.uturn.backward")}.buttonStyle(.plain).help("恢复默认")
            }
            Button(recording ? "按下组合键…":Hotkeys.shortcut(index)){
                if recording {e.finishRecording()} else {
                    Hotkeys.clear()
                    NSApp.keyWindow?.makeFirstResponder(nil)
                    e.keyWarning="";e.recording=index
                }
            }
                .monospaced().frame(minWidth:90).help("更改快捷键").accessibilityLabel(Hotkeys.labels[index]+" "+Hotkeys.shortcut(index))
        }.onDisappear{if recording {e.finishRecording()}}
    }
}
typealias ViewState<Value> = SwiftUI.State<Value>
