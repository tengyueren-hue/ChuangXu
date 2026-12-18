import SwiftUI
import ServiceManagement

struct Panel:View {
    private static let version=Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? ""
    @ObservedObject var e=Engine.shared
    var displays:[Monitor] {e.screens+e.prefs.known.values.filter{d in !e.screens.contains{$0.id==d.id}}.sorted{$0.name<$1.name}}
    var d:Monitor {displays.first{$0.id==e.selected} ?? displays[0]}
    var c:Config {e.config(d.id)}
    var live:Bool {e.screens.contains{$0.id==d.id}}
    var rows:[[ID]] {e.groups[d.id] ?? []}
    var aspect:CGFloat {
        let area=c.area(d.visible)
        return area.width/max(1,area.height)
    }
    var horizontal:Bool {c.horizontalPanel(on:d.visible)}
    var panelEnabled:Bool {c.supportsPanel && c.scrollPanel==true}
    func binding<T>(_ k:WritableKeyPath<Config,T>)->Binding<T>{
        Binding(get:{c[keyPath:k]},set:{v in e.change(d.id){$0[keyPath:k]=v}})
    }
    func spacing(_ key:WritableKeyPath<Config,Double>,_ maximum:Double)->some View {
        let value=Binding(get:{c[keyPath:key]},set:{v in
            if v != c[keyPath:key] {e.change(d.id,interactive:true){$0[keyPath:key]=v}}
        })
        return Slider(value:value,in:0...maximum,step:1,onEditingChanged:{editing in
            if !editing {e.flushLayout()}
        })
    }
    func flag(_ k:WritableKeyPath<Settings,Bool>)->Binding<Bool>{
        Binding(get:{e.prefs[keyPath:k]},set:{v in e.prefs[keyPath:k]=v;e.tile()})
    }
    func caption(_ t:String)->some View {Text(t).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)}
    var detail=false
    @ViewState var search=""
    @ViewState var filter=""

    static let sections:[(String,String,Color,String)]=[
        ("布局","rectangle.split.2x2.fill",.blue,"分栏 分行 网格 侧栏 间距 比例 屏幕 滑动面板 横向滑动 纵向滑动 自动平铺 连续滚动 平滑 行高 栏宽 恢复布局"),
        ("窗口总览","macwindow.on.rectangle",.indigo,"窗口 工作区 切换 排列 堆叠"),
        ("通用","gearshape.fill",.gray,"启动 外观 主题 权限 录屏 登录"),
        ("快捷键","keyboard.fill",.purple,"键盘 改键 速查"),
        ("屏幕留白","rectangle.inset.filled",.cyan,"工具条 边距 程序坞 Dock"),
        ("高亮","square.dashed",.orange,"边框 光晕 颜色 粗细"),
        ("专注","moon.fill",.indigo,"防窥 演示 纯净 调暗 铺满"),
        ("鼠标","cursorarrow",.mint,"悬停 激活 拖动 把手"),
        ("应用规则","square.stack.3d.up.fill",.pink,"App 排除 浮动 最小尺寸"),
        ("工作组合","square.grid.2x2.fill",.teal,"保存 恢复 工作区"),
        ("活动","chart.bar.fill",.green,"统计 记录")]
    var activeWindow:Win? {e.wins[e.active]}
    var status:String {
        if !e.trusted {return "需要辅助功能权限"}
        if e.other {return "Shoji 正在运行"}
        if !e.enabled {return "已暂停"}
        let count=e.screens.filter{e.config($0.id).tiles}.count
        return "\(count) 块屏幕平铺中 · \(e.screens.count) 块已连接"
    }
    var body:some View {
        Group {if detail {settingsBody} else {quick}}
            .toggleStyle(.switch).controlSize(.small)
    }
    @ViewBuilder var power:some View {
        if !e.trusted || e.other {
            Button(!e.trusted ? "授权辅助功能":"退出 Shoji 并接管"){e.enable()}.buttonStyle(.borderedProminent)
        } else {
            Toggle("平铺总开关",isOn:Binding(get:{e.enabled},set:{v in if v {e.enable()} else {e.pause()}})).labelsHidden().help("平铺总开关")
        }
    }
    var displayRow:some View {
        HStack {
            Image(systemName:d.visible.height>d.visible.width ? "rectangle.portrait":"display").foregroundStyle(.secondary)
            Picker("显示器",selection:$e.selected){
                ForEach(displays){screen in
                    Text(screen.name+(e.config(screen.id).tiles ? "":" · 手动")+(e.screens.contains{$0.id==screen.id} ? "":" · 离线")).tag(screen.id)
                }
            }.labelsHidden().frame(maxWidth:detail ? 255:178)
            Spacer()
            Toggle("本屏自动平铺",isOn:Binding(get:{c.tiles},set:{v in e.change(d.id){$0.autoTile=v}}))
        }
    }
    var restoreLayout:some View {
        Button {e.resetLayout(d.id)} label:{
            Label("恢复布局",systemImage:"arrow.counterclockwise")
        }
        .buttonStyle(.bordered).fixedSize()
        .help("按「"+d.name+"」的当前布局恢复窗口尺寸，保留窗口顺序、数量上限和间距。")
    }
    func quickAction(_ label:String,_ icon:String,_ on:Bool=false,_ perform:@escaping ()->Void)->some View {
        Button(action:perform){
            VStack(spacing:5){
                Image(systemName:icon).font(.system(size:16,weight:.medium))
                Text(label).font(.caption.weight(.medium))
            }.frame(maxWidth:.infinity).frame(height:51)
            .foregroundStyle(on ? Color.accentColor:Color.primary)
            .background(on ? Color.accentColor.opacity(0.14):Color.primary.opacity(0.055),in:RoundedRectangle(cornerRadius:9))
            .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected:[])
    }
    func link(_ index:Int)->some View {
        let item=Self.sections[index]
        return Button{e.openSettings?(index)}label:{
            HStack{Image(systemName:item.1).foregroundStyle(item.2);Text(item.0);Spacer();Image(systemName:"chevron.right").font(.caption).foregroundStyle(.secondary)}
                .frame(height:24).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    var quick:some View {
        let cap=e.capacity(d)
        return VStack(spacing:11){
            HStack(spacing:9){
                Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:37,height:37)
                VStack(alignment:.leading,spacing:1){Text("窗序").font(.headline);Text(status).font(.caption).foregroundStyle(.secondary)}
                Spacer();power
            }
            Divider()
            ScrollView {
                VStack(alignment:.leading,spacing:11){
                    displayRow
                    if !c.tiles {caption("本屏手动摆放，开启后按以下布局排列。")}
                    layoutPreview(cap)
                    HStack{
                        Text(cap.style.rawValue).font(.headline)
                        caption(previewLabel(cap))
                        Spacer(minLength:4)
                        restoreLayout
                    }
                    styles(cap)
                    counts(cap)
                    panelControls
                    HStack(spacing:6){
                        quickAction("重排","arrow.clockwise"){e.action(9)}.disabled(!e.enabled || !c.tiles)
                            .help("保留手动调整的比例，重排所有已开启自动平铺的屏幕。")
                        quickAction("高亮","rectangle.inset.filled",e.prefs.border){e.prefs.border.toggle();e.tile()}
                        quickAction("悬停激活","cursorarrow.motionlines",e.prefs.hover){e.prefs.hover.toggle()}
                        quickAction("防窥","circle.lefthalf.filled",e.prefs.dim){e.prefs.dim.toggle();e.tile()}
                    }
                    if e.enabled,let w=activeWindow {
                        HStack {
                            if let icon=w.app.icon {Image(nsImage:icon).resizable().frame(width:22,height:22)}
                            Toggle("平铺 "+w.name,isOn:Binding(get:{!e.prefs.excluded.contains(w.bundle)},set:{v in
                                if v {e.prefs.excluded.remove(w.bundle)} else {e.prefs.excluded.insert(w.bundle)}
                                e.tile()
                            }))
                        }
                    }
                    if !e.enabled {
                        HStack{Text("窗口间距");spacing(\.gap,32);Text("\(Int(c.gap)) pt").monospacedDigit()}
                    }
                    Divider()
                    link(1);link(9);link(3)
                    if !e.message.isEmpty {caption(e.message)}
                }.padding(1)
            }.scrollIndicators(.hidden)
            Divider()
            HStack{
                Button{e.openSettings?(0)}label:{Label("设置",systemImage:"gearshape")}.keyboardShortcut(",",modifiers:.command)
                Spacer()
                Button("退出窗序"){NSApp.terminate(nil)}.foregroundStyle(.secondary)
            }.buttonStyle(.plain)
        }.padding(16).frame(width:352)
    }
    var results:[Int] {
        [2,0,4,1,9,5,6,7,3,8,10].filter{let item=Self.sections[$0];return search.isEmpty || (item.0+item.3).localizedCaseInsensitiveContains(search)}
    }
    var settingsBody:some View {
        HStack(spacing:0){
            VStack(alignment:.leading,spacing:13){
                HStack(spacing:8){
                    Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:38,height:38)
                    VStack(alignment:.leading){Text("窗序").font(.title3.bold());Text(status).font(.caption2).foregroundStyle(.secondary)}
                }
                TextField("搜索设置",text:$search).textFieldStyle(.roundedBorder)
                    .onSubmit{if let first=results.first {e.page=first}}
                ScrollView{
                    VStack(spacing:3){
                        ForEach(results,id:\.self){i in
                            if search.isEmpty && [5,10].contains(i) {Divider().padding(.vertical,7)}
                            SidebarRow(item:Self.sections[i],selected:e.page==i){e.page=i}
                        }
                        if results.isEmpty {Text("没有匹配的设置").foregroundStyle(.secondary).padding(.top,12)}
                    }
                }
                Divider()
                HStack{Text(Self.version).foregroundStyle(.secondary);Spacer();power}
            }.padding(.horizontal,14).padding(.top,42).padding(.bottom,17).frame(width:208)
                .background(.regularMaterial)
            Divider()
            VStack(alignment:.leading,spacing:0){
                HStack{
                    Text(Self.sections[e.page].0).font(.system(size:23,weight:.bold))
                    Spacer()
                    if e.page==0 {restoreLayout}
                    if e.enabled {
                        Button("重新排列"){e.action(9)}.help("保留手动调整的比例，重排所有已开启自动平铺的屏幕。")
                    } else {Text("预览模式").foregroundStyle(.secondary)}
                }.padding(.horizontal,28).padding(.top,35).padding(.bottom,18)
                if [0,1,4,5,6].contains(e.page){displayRow.padding(.horizontal,28).padding(.bottom,15)}
                Divider()
                ScrollView {
                    VStack(alignment:.leading,spacing:21){
                        if !e.enabled && e.page != 2 {caption(e.other ? "Shoji 正在管理窗口。可先调整设置，接管后生效。":"平铺已暂停，设置会自动保存。")}
                        if [0,1,4,5,6].contains(e.page) && !c.tiles {caption("本屏为手动模式。开启本屏自动平铺后，以下设置生效。")}
                        switch e.page {
                        case 0:layoutPage
                        case 1:windowPage
                        case 2:general
                        case 3:keyboard
                        case 4:insets
                        case 5:highlight
                        case 6:focus
                        case 7:mouse
                        case 8:apps
                        case 9:worksets
                        default:activityPage
                        }
                    }.padding(.horizontal,28).padding(.vertical,22).frame(maxWidth:.infinity,alignment:.leading)
                }.id(e.page)
            }.background(Color(nsColor:.windowBackgroundColor))
        }.frame(minWidth:756,minHeight:570).ignoresSafeArea()
    }
    func previewLabel(_ cap:LayoutCapacity)->String {
        if !live {return "离线预设"}
        if let page=e.pages[d.id],page.overflow {return layoutSummary(cap)+" · "+page.label}
        if !e.enabled || !c.tiles || rows.isEmpty {
            return cap.selected.map{"布局预览 · \($0) "+cap.unit} ?? "布局预览"
        }
        return "\(rows.count) 个区块 · \(rows.flatMap{$0}.count) 个窗口"
    }
    func layoutSummary(_ cap:LayoutCapacity)->String {
        guard e.enabled && c.tiles else{return "预览"}
        if let page=e.pages[d.id] {
            if page.customized {return page.horizontal ? "自定义栏宽":"自定义行高"}
            return "每屏 \(page.count) "+cap.unit
        }
        return rows.isEmpty ? "预览":cap.style.rawValue+" · \(rows.count) 个区块"
    }
    func styles(_ cap:LayoutCapacity)->some View {
        HStack(spacing:7){
            ForEach(Style.allCases,id:\.self){style in
                let v=withStyle(style)
                ChoiceTile(name:style.rawValue,selected:cap.style==style,config:v,n:style == .grid ? 4:3,aspect:aspect,small:!detail){
                    e.selectStyle(style,on:d)
                }
            }
        }
    }
    func withStyle(_ style:Style)->Config {var v=c;v.style=style;return v}
    @ViewBuilder func counts(_ cap:LayoutCapacity)->some View {
        if cap.style != c.style {caption("可切换的"+c.style.rawValue+"数量")}
        HStack(spacing:7){
            ForEach(1...c.maxSlots(on:d.visible),id:\.self){i in
                let possible=cap.available.contains(i)
                let reason=cap.reason(i)
                ChoiceTile(name:"\(i) "+cap.unit,selected:possible && cap.selected==i,config:c,n:i,aspect:aspect,small:!detail){
                    e.selectCount(i,on:d)
                }.disabled(!possible).opacity(possible ? 1:0.42)
                    .help(reason ?? "选择 \(i) "+cap.unit)
                    .accessibilityHint(reason ?? "")
            }
        }
        if let text=cap.notice {
            HStack(alignment:.firstTextBaseline,spacing:6){
                Image(systemName:"info.circle.fill").foregroundStyle(cap.selected==c.limit ? Color.secondary:Color.orange)
                Text(text).fixedSize(horizontal:false,vertical:true)
            }.font(.caption).accessibilityElement(children:.combine)
        }
    }
    func pager(_ page:WindowPage)->some View {
        HStack {
            Button(page.horizontal ? "上一栏":"上一行"){e.turn(d.id,-1)}.disabled(page.position<=0)
            Spacer();Text(page.label).monospacedDigit();Spacer()
            Button(page.horizontal ? "下一栏":"下一行"){e.turn(d.id,1)}.disabled(page.position>=page.maxPosition)
        }
    }
    var scrollHint:String {
        horizontal
            ? "在栏间或底部滑条处，上下拨动滚轮或左右滑动触控板。"
            : "在行间或右侧滑条上下滚动。"
    }
    @ViewBuilder var panelControls:some View {
        if c.supportsPanel {
            HStack {
                Toggle(isOn:Binding(get:{c.scrollPanel==true},set:{v in e.change(d.id){$0.scrollPanel=v}})){
                    Label(horizontal ? "横向滑动":"纵向滑动",systemImage:horizontal ? "arrow.left.arrow.right":"arrow.up.arrow.down")
                }.help("仅对「"+d.name+"」开启滑动面板。"+scrollHint)
                Spacer()
                Toggle("连续滚动",isOn:Binding(get:{panelEnabled && c.continuous != false},set:{v in e.change(d.id){$0.continuous=v}}))
                    .disabled(!panelEnabled)
                    .help(horizontal ? "打开可平滑滚动，关闭后按整栏切换。":"打开可平滑滚动，关闭后按整行切换。")
            }
            if panelEnabled {
                if c.continuous != false && !e.canCapture {
                    HStack {
                        caption(horizontal ? "未授权录屏，暂按整栏切换。":"未授权录屏，暂按整行切换。")
                        Spacer()
                        Button("授权窗口预览"){e.requestPreview()}.buttonStyle(.borderedProminent)
                    }
                    if detail {caption("连续滚动需要屏幕录制权限来显示窗口局部。画面仅保存在内存中。")}
                }
                caption(scrollHint)
                if detail {
                    if c.continuous != false && e.canCapture {
                        caption("可停在任意位置。点按部分露出的窗口即可完整显示。")
                    } else if c.continuous == false {
                        caption((horizontal ? "每次切换一栏":"每次切换一行")+"，屏幕外的窗口会暂时最小化。")
                    }
                }
                if let page=e.pages[d.id],page.overflow {pager(page)}
            }
        }
    }
    func sample(_ cap:LayoutCapacity)->Plan? {
        var config=withStyle(cap.style)
        guard let n=cap.selected ?? cap.available.filter({$0<=c.limit}).max() else{return nil}
        config.limit=n
        return layout(config,d.visible,Array(repeating:.zero,count:n))
    }
    var preview:some View {layoutPreview(e.capacity(d))}
    func layoutPreview(_ cap:LayoutCapacity)->some View {
        let blocks:[(CGRect,[ID])]
        if let doc=e.renderers[d.id]?.latest,doc.page.overflow {
            // Include clipped previews even when no whole native tile is visible.
            blocks=doc.slices.map{(doc.box($0).intersection(doc.area),[doc.page.ids[$0]])}
        } else {
            let plan=e.enabled && live && !rows.isEmpty ? e.plans[d.id]:sample(cap)
            blocks=(0..<(plan?.boxes.count ?? 0)).compactMap{k in
                plan?.boxes[k].map{($0,rows[k,safe:true] ?? [])}
            }
        }
        let r=d.visible,scale=min((detail ? 385:294)/r.width,(detail ? 186:138)/r.height)
        return ZStack {
            RoundedRectangle(cornerRadius:13).fill(Color.primary.opacity(0.045))
            ZStack(alignment:.topLeading){
                RoundedRectangle(cornerRadius:7).fill(Color.primary.opacity(0.09))
                ForEach(blocks.indices,id:\.self){k in
                    let (box,group)=blocks[k]
                    block(k,box,scale,group)
                        .offset(x:(box.minX-r.minX)*scale+1,y:(box.minY-r.minY)*scale+1)
                }
            }.frame(width:r.width*scale,height:r.height*scale)
        }.frame(height:detail ? 212:158)
        .overlay {
            if !detail,e.pages[d.id]?.overflow==true {SwipeSurface(display:d.id,wheelOnly:true)}
        }
    }
    func block(_ k:Int,_ b:CGRect,_ scale:CGFloat,_ g:[ID])->some View {
        let w=e.enabled ? g.first.flatMap{e.wins[$0]}:nil
        let app=w?.app ?? e.samplesByScreen[d.id]?[k,safe:true]
        let label=app?.localizedName ?? (k==0 ? "主窗口":"窗口 "+String(k+1))
        let current=w?.id==e.active || (w==nil && k==0)
        let width=max(1,b.width*scale-2),height=max(1,b.height*scale-2)
        let tint=Color(nsColor:e.prefs.accent)
        let show=e.prefs.border && (current || e.prefs.highlight=="全部窗口")
        let thickness=show ? CGFloat(e.prefs.lineWidth ?? 2):1
        return ZStack {
            RoundedRectangle(cornerRadius:5).fill(Color(nsColor:.controlBackgroundColor))
                .shadow(color:current && e.prefs.highlight=="光晕" ? tint:.clear,radius:8)
                .overlay(RoundedRectangle(cornerRadius:5).strokeBorder(show ? tint.opacity(current ? 1:0.55):Color.secondary.opacity(0.18),lineWidth:thickness))
            VStack(spacing:2) {
                if let icon=app?.icon,height>36,width>30 {
                    Image(nsImage:icon).resizable().frame(width:height>58 ? 28:18,height:height>58 ? 28:18)
                }
                if height>13 && width>18 {
                    Text(label).font(.caption.weight(current ? .semibold:.medium)).lineLimit(1).minimumScaleFactor(0.65)
                }
            }.padding(.horizontal,4)
            if !current && e.prefs.dim {RoundedRectangle(cornerRadius:5).fill(.black.opacity(e.prefs.shade ?? 0.36))}
        }.frame(width:width,height:height)
        .overlay(alignment:.topTrailing){
            if g.count>1 {
                Label(String(g.count),systemImage:"square.stack.3d.up.fill").font(.system(size:9)).padding(3)
                    .background(.thinMaterial,in:Capsule()).padding(3)
            }
        }
        .contentShape(Rectangle())
        .accessibilityLabel(label+(g.count>1 ? "，堆叠 \(g.count) 个窗口":""))
        .onTapGesture{if let w {e.focus(w.id)}}
        .onDrag{w.map{NSItemProvider(object:String($0.id) as NSString)} ?? NSItemProvider()}
        .onDrop(of:["public.text"],isTargeted:nil){items in
            guard let w,let item=items.first else{return false}
            _=item.loadObject(ofClass:NSString.self){v,_ in
                if let str=v as? String,let id=ID(str){DispatchQueue.main.async{e.move(id,to:w.screen,target:w.id)}}
            }
            return true
        }
    }
    func panelPreview(_ page:WindowPage)->some View {
        let across=page.horizontal
        let strip=across ? AnyLayout(HStackLayout(spacing:6)):AnyLayout(VStackLayout(spacing:6))
        let tile=across ? AnyLayout(VStackLayout(spacing:5)):AnyLayout(HStackLayout(spacing:6))
        let end=page.customized ? page.end:min(page.ids.count,Int(ceil(page.position))+page.count)
        let before=page.first>0 ? e.wins[page.ids[page.first-1]]?.name : nil
        let after=end<page.ids.count ? e.wins[page.ids[end]]?.name : nil
        return VStack(spacing:6) {
            HStack {
                Image(systemName:across ? "arrow.left.arrow.right":"arrow.up.arrow.down")
                Text(across ? "横向滑动面板":"纵向滑动面板").bold()
                Spacer()
                Text(page.label).monospacedDigit()
            }
            if !across {caption(page.position<=0 ? "已到顶部":"↑  "+(before ?? "向上滚动"))}
            strip {
                ForEach(page.first..<end,id:\.self){index in
                    let id=page.ids[index]
                    tile {
                        if let icon=e.wins[id]?.app.icon {Image(nsImage:icon).resizable().frame(width:21,height:21)}
                        Text(e.wins[id]?.name ?? "窗口").lineLimit(1)
                        if !across {Spacer()}
                        Text(String(index+1)).font(.caption).foregroundStyle(.secondary)
                    }.padding(.horizontal,across ? 4:10).frame(maxWidth:.infinity).frame(height:across ? 80:36)
                    .background(Color.accentColor.opacity(0.12),in:RoundedRectangle(cornerRadius:8))
                }
            }
            if across {
                HStack {
                    caption(page.position<=0 ? "已到左端":"←  "+(before ?? "向左滚动"))
                    Spacer()
                    caption(page.position>=page.maxPosition ? "已到右端":(after ?? "向右滚动")+"  →")
                }
            } else {caption(page.position>=page.maxPosition ? "已到底部":"↓  "+(after ?? "向下滚动"))}
        }.padding(10).background(Color.primary.opacity(0.04),in:RoundedRectangle(cornerRadius:12))
            .overlay(SwipeSurface(display:d.id))
            .help(across ? "在预览上滚动，或点按左半边、右半边切换一栏。":"在预览上滚动，或点按上半边、下半边切换一行。")
    }
    @ViewBuilder var layoutPage:some View {
        let cap=e.capacity(d)
        if live && e.enabled,let page=e.pages[d.id],page.overflow {
            panelPreview(page)
        } else {layoutPreview(cap)}
        if !live {caption(d.estimated ? "离线预设 · 预览尺寸为示意，接入后按实际可用区域重算。":"离线预设 · 已按上次连接的尺寸预览。")}
        else {caption("\(Int(d.visible.width)) × \(Int(d.visible.height)) pt 可用区域   ·   "+layoutSummary(cap)+"   ·   本屏独立保存")}
        SectionCard("布局方式"){
            styles(cap)
            Divider()
            if cap.style==c.style {Text(panelEnabled ? "每屏显示":"窗口上限").font(.headline)}
            counts(cap)
            panelControls
        }
        if live,e.scrolling(d.id),let page=e.pages[d.id],!page.customized,page.heights.count>1,
           let low=page.heights.min(),let high=page.heights.max(),high-low>1 {
            caption((page.horizontal ? "受窗口最小宽度限制，栏宽已调整为 ":"受窗口最小高度限制，行高已调整为 ")+page.heights.map{String(Int($0))}.joined(separator:" / ")+" pt。")
        }
        if cap.notice==nil && c.tiles && !panelEnabled && e.enabled && live && rows.count<min(c.limit,e.order.filter{e.wins[$0]?.screen==d.id && !e.floating.contains($0)}.count) {
            caption("受屏幕或窗口最小尺寸限制，当前平铺 \(rows.count) 个区块。其余窗口"+(c.stack ? "优先堆叠，放不下时居中。":"居中浮动。"))
        }
        if c.style == .columns && !horizontal {
            caption("此屏分栏为上下排列，与分行共用滑动面板设置。")
        }
        SectionCard("尺寸与间距"){
        if panelEnabled && c.continuous != false && e.canCapture {
            caption(horizontal ? "拖动窗口的左边缘或右边缘，单独调整栏宽。其他窗口大小不变，可左右滚动查看。":"拖动窗口的上边缘或下边缘，单独调整行高。其他窗口大小不变，可上下滚动查看。")
        } else {
            caption("拖动窗口边缘时，其他窗口会随之调整，保持整屏平铺。")
        }
        if c.style == .grid || c.style == .side {
            Picker("主窗口",selection:Binding(get:{c.ratio},set:{v in e.change(d.id){$0.ratio=v;$0.cuts=[:]}})){
                Text("一半").tag(0.5);Text("60%").tag(0.6);Text("2/3").tag(2.0/3)
            }.pickerStyle(.segmented)
        }
        slider("间距",\.gap,32)
        Button("调整四边留白…"){e.page=4}
        }
        SectionCard("新窗口与排列"){
        Picker("新窗口",selection:binding(\.main)){Text("下一个空区块").tag(false);Text("主区块").tag(true)}
        if !panelEnabled {
        Picker("屏幕已满",selection:binding(\.stack)){Text("堆叠").tag(true);Text("居中浮动").tag(false)}
        Picker("移入满屏",selection:binding(\.swap)){Text("交换位置").tag(true);Text("加入堆叠").tag(false)}
        }
        }
        Button("设为新屏幕默认"){var layout=c;layout.autoTile=nil;e.prefs.defaults=layout}
        Button("将本屏布局应用到所有已知屏幕"){
            var layout=c
            for s in displays {
                layout.autoTile=e.config(s.id).autoTile
                e.prefs.screens[s.id]=layout
            }
            e.tile()
        }.help("保留各屏幕的自动平铺开关")
    }
    func slider(_ label:String,_ key:WritableKeyPath<Config,Double>,_ max:Double)->some View{
        HStack{Text(label);spacing(key,max);Text("\(Int(c[keyPath:key])) pt").monospacedDigit().frame(width:50,alignment:.trailing)}
    }
    @ViewBuilder var windowPage:some View {
        if e.enabled && live {
            if c.tiles {
                preview
                caption("点按窗口激活，或将下方窗口拖到预览中的区块交换。")
            }
            ForEach(e.order,id:\.self){id in
                if let w=e.wins[id],w.screen==d.id {
                    HStack {
                        if let icon=w.app.icon {Image(nsImage:icon).resizable().frame(width:24,height:24)}
                        Button(w.name){e.focus(id)}.buttonStyle(.plain)
                        Spacer()
                        Text(rows.firstIndex(where:{$0.contains(id)}).map{"区块 \($0+1)"} ?? (e.pages[d.id]?.ids.contains(id)==true ? "面板外":"浮动")).foregroundStyle(.secondary)
                        Menu {
                            if c.tiles {
                            Button("铺满 / 还原"){e.active=id;e.action(11)}
                            Button("浮动 / 平铺"){e.active=id;e.action(12)}
                            Button("设为主窗口"){e.active=id;e.action(13)}
                            }
                            ForEach(e.screens.filter{$0.id != d.id}){s in Button("移至 "+s.name){e.move(id,to:s.id)}}
                            Button(e.prefs.excluded.contains(w.bundle) ? "重新管理此应用":"排除此应用"){if !e.prefs.excluded.insert(w.bundle).inserted {e.prefs.excluded.remove(w.bundle)};e.tile()}
                        } label:{Image(systemName:"ellipsis")}.menuStyle(.borderlessButton).frame(width:28)
                    }.onDrag{NSItemProvider(object:String(id) as NSString)}
                }
            }
        } else if let apps=e.samplesByScreen[d.id],!apps.isEmpty {
            SectionCard("本屏应用"){
                ForEach(apps.indices,id:\.self){idx in
                    let app=apps[idx]
                    HStack{
                        if let icon=app.icon {Image(nsImage:icon).resizable().frame(width:26,height:26)}
                        Text(app.localizedName ?? "应用")
                        Spacer()
                        Button("切换"){app.activate(options:[])}
                    }
                }
                caption("仅预览前五个窗口。接管后可拖动交换、移动到其他屏幕。")
            }
        } else {ContentUnavailableView("暂无可用窗口",systemImage:"macwindow.on.rectangle")}
    }
    @ViewBuilder var worksets:some View {
        SectionCard("工作区"){

            Picker("工作区",selection:Binding(get:{e.desk},set:{e.workspace($0)})){ForEach(1...4,id:\.self){Text(String($0)).tag($0)}}.pickerStyle(.segmented)
            caption("切换时最小化其他工作区窗口，暂停时全部恢复。")
        }.disabled(!e.enabled)
        SectionCard("工作组合"){
            HStack{TextField("组合名称",text:$e.title);Button("保存组合"){e.save(e.title);e.title=""}.disabled(e.title.isEmpty)}
            caption("打开组合会启动缺少的应用，并隐藏组合外的受管应用。")
            ForEach(e.prefs.saved.keys.sorted(),id:\.self){name in HStack{Button(name){e.load(name)};Spacer();Button("删除"){e.prefs.saved[name]=nil}}}
        }.disabled(!e.enabled)
    }
    @ViewBuilder var general:some View {
        SectionCard("启动与外观"){
        Toggle("登录时启动",isOn:Binding(get:{e.login},set:{v in do{if v{try SMAppService.mainApp.register()}else{try SMAppService.mainApp.unregister()};e.login=v}catch{e.message=error.localizedDescription}}))
            Picker("外观",selection:option(\.theme,0)){Text("跟随系统").tag(0);Text("浅色").tag(1);Text("深色").tag(2)}
                .pickerStyle(.segmented).onChange(of:e.prefs.theme){_,_ in e.prefs.applyAppearance()}
            HStack{Text("自动平铺");Spacer();power}
            Button("还原并暂停"){e.pause(true)}.disabled(!e.enabled)
        }
        SectionCard("权限"){
            access("辅助功能",e.trusted,"Accessibility")
            access("屏幕与系统录音",e.canCapture,"ScreenCapture")
            caption("辅助功能用于摆放窗口。连续滑动使用屏幕录制权限显示局部预览，预览仅保留在内存中。")
        }
        if !e.message.isEmpty {caption(e.message)}
        caption("窗序 \(Self.version) · macOS 窗口管理")
    }
    func access(_ title:String,_ ok:Bool,_ pane:String)->some View {
        HStack{
            Label(title,systemImage:ok ? "checkmark.circle.fill":"exclamationmark.circle")
                .foregroundStyle(ok ? Color.primary:.orange)
            Spacer();Text(ok ? "已允许":"未允许").foregroundStyle(.secondary)
            Button("系统设置"){if let url=URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_"+pane){NSWorkspace.shared.open(url)}}
        }
    }
    func option<T>(_ path:WritableKeyPath<Settings,T?>,_ fallback:T)->Binding<T>{
        Binding(get:{e.prefs[keyPath:path] ?? fallback},set:{v in e.prefs[keyPath:path]=v;e.overlays.update(e)})
    }
    @ViewBuilder var insets:some View {
        preview
        SectionCard("屏幕边缘"){
            Toggle("所有屏幕使用相同留白",isOn:Binding(get:{e.prefs.linkedInsets==true},set:{v in e.prefs.linkedInsets=v;if v {e.change(d.id){_ in}}}))
            caption("为额外的工具栏留出空间。系统菜单栏和程序坞已自动扣除。")
            slider("上方",\.top,240);slider("下方",\.bottom,240)
            slider("左侧",\.left,240);slider("右侧",\.right,240)
            Button("清空留白"){e.change(d.id){$0.left=0;$0.top=0;$0.right=0;$0.bottom=0}}
        }
    }
    @ViewBuilder var highlight:some View {
        preview
        SectionCard("窗口高亮"){
            Picker("样式",selection:Binding(get:{e.prefs.highlight},set:{v in
                e.prefs.border=v != "关闭";if v != "关闭" {e.prefs.outline=v};e.overlays.update(e)
            })){
                ForEach(["关闭","当前窗口","全部窗口","光晕"],id:\.self){Text($0)}
            }.pickerStyle(.segmented)
            HStack{Text("粗细");Slider(value:option(\.lineWidth,2),in:1...6,step:1);Text("\(Int(e.prefs.lineWidth ?? 2)) pt").monospacedDigit()}
            HStack(spacing:14){
                Text("颜色")
                ForEach(Settings.colors.indices,id:\.self){i in
                    let label=["系统强调色","蓝色","紫色","粉色","橙色","绿色"][i]
                    Button{e.prefs.tint=i;e.overlays.update(e)}label:{
                        Circle().fill(Color(nsColor:Settings.colors[i])).frame(width:25,height:25)
                            .overlay{if (e.prefs.tint ?? 0)==i {Image(systemName:"checkmark").font(.caption.bold()).foregroundStyle(.white)}}
                    }.buttonStyle(.plain).help(label).accessibilityLabel(label)
                }
            }
        }
    }
    @ViewBuilder var focus:some View {
        preview
        SectionCard("防窥模式"){
            Toggle("调暗非当前窗口",isOn:flag(\.dim))
            HStack{Text("调暗程度");Slider(value:option(\.shade,0.36),in:0.1...0.88);Text("\(Int((e.prefs.shade ?? 0.36)*100))%")}
            caption("仅提供视觉弱化，屏幕共享时信息仍可能可见。")
        }
        SectionCard("纯净屏幕"){
            Picker("背景",selection:option(\.backdrop,0)){Text("石墨").tag(0);Text("岩灰").tag(1);Text("雾白").tag(2)}.pickerStyle(.segmented)
            HStack{
                Button(e.clean[d.id]==nil ? "仅显示当前窗口":"退出纯净屏幕"){e.action(26)}
                Button(e.zoom[d.id]==nil ? "铺满当前窗口":"还原大小"){e.action(11)}
            }.disabled(!e.enabled || !c.tiles || activeWindow?.screen != d.id)
            caption("请先激活所选屏幕上的窗口。纯净屏幕只影响当前屏幕。")
        }
    }
    @ViewBuilder var mouse:some View {
        SectionCard("指针与窗口"){
            Toggle("在窗口顶部显示快捷操作",isOn:flag(\.grip))
            caption("悬停或点按窗口上方的短条，切换堆叠窗口、设为主窗口、专注、移到其他屏幕或浮动。按住 ⌥ 点按浮动，可按标题前缀设为始终浮动。")
            Toggle("悬停激活窗口",isOn:flag(\.hover))
            HStack{Text("停留时间");Slider(value:option(\.hoverDelay,0.35),in:0.1...1,step:0.05);Text(String(format:"%.2f 秒",e.prefs.hoverDelay ?? 0.35))}
        }
        SectionCard("拖放与滚动"){
            Label("拖动标题栏，松开即可与目标窗口交换位置。",systemImage:"arrow.left.arrow.right")
            Label("拖动窗口边缘，其他窗口跟随调整。连续滚动时可单独调栏宽或行高。",systemImage:"arrow.left.and.right")
            Label("拖到另一块屏幕，按该屏设置排列。",systemImage:"display.2")
            Label("横向滑动面板可在栏间或底部滑条滚动，也可用触控板左右滑动。",systemImage:"arrow.left.arrow.right")
            Label("纵向滑动面板可在行间或右侧滑条上下滚动。",systemImage:"arrow.up.and.down")
        }
    }
    @ViewBuilder var keyboard:some View {
        SectionCard("快捷键前缀"){
            Picker("组合",selection:$e.prefs.mods){Text("⌃ ⇧").tag(0);Text("⌃ ⌥").tag(1);Text("⌥ ⌘").tag(2)}
                .pickerStyle(.segmented).onChange(of:e.prefs.mods){_,_ in Hotkeys.install()}
            caption("点击按键后输入新组合，Esc 取消，Delete 停用。自定义组合不跟随前缀。")
            Button("恢复默认按键"){e.prefs.keyOverrides=nil;e.prefs.mods=0;Hotkeys.install()}
            if !e.message.isEmpty {caption(e.message)}
        }
        TextField("查找操作",text:$filter).textFieldStyle(.roundedBorder)
        ForEach(["常用","移动与切换","大小与布局","更多"].indices,id:\.self){k in
            let ids=[[21,29,30,9,10,11,12],[13,14,15,16,17,18,19,22,24,25],[27,28,0,1,2,3,4,5,6,7,8],[20,23,26]][k]
            let shown=ids.filter{filter.isEmpty || Hotkeys.labels[$0].localizedCaseInsensitiveContains(filter)}
            if !shown.isEmpty {
                SectionCard(["常用","移动与切换","大小与布局","更多"][k]){
                    ForEach(shown,id:\.self){i in ShortcutEditor(index:i)}
                }
            }
        }
    }
    @ViewBuilder var activityPage:some View {
        SectionCard("最近七天"){
            Toggle("在本机统计操作次数",isOn:option(\.recordActivity,false))
            caption("仅记录日期、操作类型和次数，不记录窗口标题或内容。")
            ForEach(["纳入平铺","窗口换位","跨屏移动","打开面板","窗口操作栏","快捷键"],id:\.self){label in
                let values=week(label)
                HStack{
                    Text(label).frame(width:95,alignment:.leading)
                    HStack(alignment:.bottom,spacing:6){
                        ForEach(values.indices,id:\.self){i in
                            let height=Double(values[i])/Double(max(1,values.max() ?? 1))
                            RoundedRectangle(cornerRadius:3).fill(Color.accentColor.opacity(values[i]>0 ? 0.8:0.18)).frame(height:3+height*27)
                        }
                    }.frame(height:32,alignment:.bottom)
                    Text("\(values.reduce(0,+)) 次").monospacedDigit().frame(width:75,alignment:.trailing)
                }
            }
            Button("清空统计"){e.activity=[:];UserDefaults.standard.removeObject(forKey:"activity")}.disabled(e.activity.isEmpty)
        }
    }
    func week(_ label:String)->[Int] {
        let cal=Calendar.current,today=cal.startOfDay(for:Date())
        return (-6...0).map{day in
            let key=String(Int(cal.date(byAdding:.day,value:day,to:today)!.timeIntervalSince1970))
            return e.activity[key]?[label] ?? 0
        }
    }
    func sizeText(_ size:CGSize)->String {
        let w=size.width>0 ? String(Int(size.width)):"—"
        let h=size.height>0 ? String(Int(size.height)):"—"
        return w+" × "+h+" pt"
    }
    func appName(_ id:String)->String {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier:id)?.deletingPathExtension().lastPathComponent ?? id
    }
    @ViewBuilder var apps:some View {
        SectionCard("应用平铺"){
            caption("企业微信、微信和 QQ 仅平铺主窗口。聊天记录和其他子窗口保持浮动。")
            Menu("添加不平铺的应用"){
                ForEach(NSWorkspace.shared.runningApplications.filter{$0.activationPolicy == .regular},id:\.processIdentifier){app in
                    if let key=app.bundleIdentifier,!e.prefs.excluded.contains(key){
                        Button(app.localizedName ?? key){e.prefs.excluded.insert(key);e.tile()}
                    }
                }
            }
        Text("始终浮动").bold()
        if let w=e.wins[e.active] {
            HStack{TextField(w.name+" 的标题前缀",text:$e.prefix);Button("添加"){e.prefs.rules[w.bundle,default:[]].append(e.prefix);e.prefix="";e.tile()}.disabled(e.prefix.isEmpty)}
        }
        ForEach(e.prefs.rules.keys.sorted(),id:\.self){app in
            ForEach(e.prefs.rules[app] ?? [],id:\.self){rule in HStack{Text(app+" · "+rule).lineLimit(1);Spacer();Button("移除"){e.prefs.rules[app]?.removeAll{$0==rule};e.tile()}}}
        }
        Text("排除的应用").bold()
        if e.prefs.excluded.isEmpty {caption("可从窗口列表的更多菜单中排除应用。")}
        ForEach(e.prefs.excluded.sorted(),id:\.self){app in HStack{Text(appName(app));Spacer();Button("移除"){e.prefs.excluded.remove(app);e.tile()}}}
        }
        SectionCard("最小尺寸"){
            ForEach(e.prefs.minimum.keys.sorted(),id:\.self){app in
                if let size=e.prefs.minimum[app] {
                    HStack{Text(appName(app));Spacer();Text(sizeText(size)).foregroundStyle(.secondary);Button("重置"){e.prefs.minimum[app]=nil;e.sessionMin.removeAll();e.tile()}}
                }
            }
            Button("重新学习窗口最小尺寸"){e.prefs.minimum=[:];e.sessionMin.removeAll();e.tile()}
        }
    }
}

private final class WheelSurface:NSView {
    var display=""
    var wheelOnly=false
    override func hitTest(_ point:NSPoint)->NSView? {
        if wheelOnly && NSApp.currentEvent?.type != .scrollWheel {return nil}
        return super.hitTest(point)
    }
    override func scrollWheel(with event:NSEvent) {
        let e=Engine.shared
        e.input(event,display)
    }
    override func mouseDown(with event:NSEvent) {
        let point=convert(event.locationInWindow,from:nil)
        let engine=Engine.shared
        let previous=engine.pages[display]?.horizontal==true ? point.x<bounds.midX:point.y>bounds.midY
        engine.turn(display,previous ? -1:1)
    }
}
private struct SwipeSurface:NSViewRepresentable {
    let display:String
    var wheelOnly=false
    func makeNSView(context:Context)->WheelSurface {
        let view=WheelSurface();view.display=display;view.wheelOnly=wheelOnly;return view
    }
    func updateNSView(_ view:WheelSurface,context:Context){view.display=display;view.wheelOnly=wheelOnly}
}
