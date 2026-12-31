import SwiftUI
import UniformTypeIdentifiers

private let table = Color(red:0.956,green:0.959,blue:0.971)
private let muted = Color(red:0.38,green:0.395,blue:0.45)
private let line = Color.black.opacity(0.085)
private let active = Color(red:0.07,green:0.46,blue:0.32)

private struct SoftIcon: View {
 let icon:String, caption:String
 let action:()->Void
 @State private var over=false
 init(_ icon:String,_ caption:String,action:@escaping ()->Void){
  self.icon=icon; self.caption=caption; self.action=action
 }
 var body:some View{
  Button(action:action){
   Image(systemName:icon).font(.system(size:15,weight:.medium))
    .foregroundColor(over ? accent:muted).frame(width:30,height:30)
    .background(over ? pale:Color.clear,in:RoundedRectangle(cornerRadius:8))
    .contentShape(Rectangle())
  }.buttonStyle(.plain).help(caption).accessibilityLabel(caption).onHover{over=$0}
 }
}

private struct BoardField:View {
 var body:some View{
  Canvas{ctx,size in
   var dots=Path()
   for x in stride(from:CGFloat(10),to:size.width,by:19){
    for y in stride(from:CGFloat(11),to:size.height,by:19){
     dots.addEllipse(in:CGRect(x:x,y:y,width:1.25,height:1.25))
    }
   }
   ctx.fill(dots,with:.color(ink.opacity(0.095)))
  }.background(table).allowsHitTesting(false).accessibilityHidden(true)
 }
}

// Display the saved PDF-compatible page at screen resolution. The numerical
// comparison still uses the original preview's pixel grid, independently.
private struct PrintView:NSViewRepresentable{
 var url:URL
 var index:Int
 final class Page:NSView{
  var doc:CGPDFDocument?
  var number=0
  var path:URL?
  override func draw(_ dirtyRect:NSRect){
   guard let c=NSGraphicsContext.current?.cgContext,let p=doc?.page(at:number+1) else{return}
   let r=p.getBoxRect(.bleedBox)
   guard r.width>0,r.height>0 else{return}
   c.saveGState();defer{c.restoreGState()}
   c.clip(to:bounds);c.interpolationQuality = .high
   c.scaleBy(x:bounds.width/r.width,y:bounds.height/r.height)
   c.translateBy(x:-r.minX,y:-r.minY);c.drawPDFPage(p)
  }
 }
 func makeNSView(context:Context)->Page{Page()}
 func updateNSView(_ view:Page,context:Context){
  if view.path != url {view.path=url;view.doc=CGPDFDocument(url as CFURL)}
  view.number=index;view.needsDisplay=true
 }
}

struct LightView:View{
 @ObservedObject var m:StateModel
 @State private var hover=false
 @State private var expanded=false
 @State private var zoom=1
 @State private var onSize=false
 private let clock=Timer.publish(every:1.5,on:.main,in:.common).autoconnect()
 private var locked:Bool{m.busy || m.waiting}
 private var ready:Bool{m.incoming && m.input != nil}
 private var success:Bool{m.exported != nil && m.warning.isEmpty && !locked}
 private var isPartial:Bool{m.job != nil && m.exported==nil && !m.warning.isEmpty && !locked}
 private var notes:String{(m.input?["notes"] as? [String] ?? []).joined(separator:"\n")}
 private var currentReport:String{m.job==nil ? notes:m.report}
 private var reportText:String{[m.warning,currentReport,m.score].filter{!$0.isEmpty}.joined(separator:"\n\n")}
 private var review:String?{
  if m.incoming && m.images[1]==nil{return "已生成，预览不可用"}
  if m.report.contains("字体替换"){return "已替换字体"}
  if ["请校样","透明备用图","请检查未保留的文字"].contains(where:m.report.contains){return "已生成，需校样"}
  return nil
 }
 private func chooseSource(){if let u=choose(){m.receive(u);zoom=1}}
 private func mode(_ incoming:Bool){
  m.showProof=false
  if m.incoming != incoming{m.reset();m.incoming=incoming;zoom=1}
 }
 private func reveal(_ u:URL){NSWorkspace.shared.activateFileViewerSelecting([u])}
 private var menu:some View{
  Menu{
   Button("安装 Figma 插件…"){m.plugin()}
   Button("载入示例"){m.receive(assets.child("Demo.layerport"));zoom=1}
   Button("对比两张 PNG…"){m.showProof=true}
   Divider()
   Toggle("自动接收",isOn:$m.autoReceive)
   if m.autoReceive{
    Button("添加接收文件夹…"){
     if let u=choose(true,"同时接收此文件夹"){UserDefaults.standard.set(u,forKey:"receiveFolder");m.extraFolder=u}
    }
    if let u=m.extraFolder{
     Button("移除接收文件夹「\(u.lastPathComponent)」"){
      UserDefaults.standard.removeObject(forKey:"receiveFolder");m.extraFolder=nil
     }
    }
   }
   if m.incoming{
    Toggle("复用未修改的 AI",isOn:$m.allowReuse)
   }
   Toggle("手动运行 AI 脚本",isOn:$m.manual)
   Divider()
   Text("LayerPort 0.9.2  ·  预览版")
  }label:{Image(systemName:"gearshape").font(.system(size:16,weight:.medium)).foregroundColor(muted).frame(width:28,height:28)}
  .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("设置与工具").accessibilityLabel("设置与工具")
 }
 private var header:some View{
  ZStack{
   HStack(spacing:9){
    Image(systemName:"square.3.layers.3d").font(.system(size:16,weight:.bold)).foregroundColor(.white)
     .frame(width:29,height:29).background(accent.gradient,in:RoundedRectangle(cornerRadius:8))
    Text("LayerPort").font(.system(size:18,weight:.bold,design:.rounded)).tracking(-0.35)
    Spacer()
    if m.showProof{Button("返回"){m.showProof=false}.buttonStyle(.plain).foregroundColor(accent)}
    else{
     if ready || m.input != nil {SoftIcon("folder","更换文件"){chooseSource()}.keyboardShortcut("o")}
     if !ready && m.incoming {Button("安装插件"){m.plugin()}.buttonStyle(.plain).foregroundColor(muted).padding(.trailing,4)}
     menu
    }
   }
   if m.showProof {Text("校样对比").fontWeight(.semibold)}
   else{
    Menu{
     Button("Figma → Illustrator"){mode(true)}
     Button("Illustrator → Figma"){mode(false)}
    } label:{
     Text(m.incoming ? "Figma   →   Illustrator":"Illustrator   →   Figma")
    }.menuStyle(.borderlessButton).menuIndicator(.visible).fixedSize().font(.system(size:13,weight:.semibold))
     .padding(.horizontal,11).padding(.vertical,6).background(table,in:RoundedRectangle(cornerRadius:8))
     .help("切换转换方向").accessibilityLabel("转换方向")
   }
  }.padding(.horizontal,21).frame(height:58).disabled(locked)
 }
 @ViewBuilder private func mainAction(_ title:String,_ icon:String,action:@escaping ()->Void)->some View{
  Button(action:action){
   HStack(spacing:8){
    if m.busy{ProgressView().controlSize(.small).colorInvert()}
    else {Image(systemName:icon).font(.system(size:14,weight:.semibold))}
    Text(m.busy ? "正在生成…":title).font(.system(size:14,weight:.semibold))
   }.frame(maxWidth:.infinity).frame(height:42).foregroundColor(.white)
    .background(accent,in:RoundedRectangle(cornerRadius:10)).contentShape(Rectangle())
  }.buttonStyle(.plain).disabled(m.busy)
 }
 private var empty:some View{
  ZStack{
   BoardField()
   VStack(spacing:20){
    if let image=m.images[0]{
     Image(nsImage:image).resizable().scaledToFit().frame(maxWidth:440,maxHeight:230).shadow(color:.black.opacity(0.09),radius:10,y:4)
    }else{
     ZStack{
      ForEach(0..<3){i in
       RoundedRectangle(cornerRadius:15,style:.continuous)
        .fill([Color(red:0.77,green:0.70,blue:1),accent,Color.white][i])
        .frame(width:74,height:87)
        .overlay{if i==2{Image(systemName:m.incoming ? "arrow.down.to.line":"square.dashed").font(.system(size:30,weight:.semibold)).foregroundColor(accent)}}
        .shadow(color:ink.opacity(0.12),radius:5,y:3)
        .rotationEffect(.degrees([-14,1,10][i])).offset(x:CGFloat(i-1)*19,y:i==1 ? -6:0)
      }
     }.frame(height:118)
    }
    Text(m.incoming ? "拖入 .layerport 文件":(success ? "已导出当前画板":"Illustrator 当前画板")).font(.system(size:20,weight:.semibold))
    if !m.warning.isEmpty{feedback.frame(maxWidth:380)}
    if m.waiting{manualAction.frame(width:280)}
    else if m.incoming{
     mainAction("选择文件","folder"){chooseSource()}.frame(width:158).keyboardShortcut("o")
     Button("试用示例"){m.receive(assets.child("Demo.layerport"))}.buttonStyle(.plain).foregroundColor(muted)
    }else if let url=m.exported{
     mainAction("显示文件","folder"){reveal(url)}.frame(width:170)
     Button("重新导出"){m.go()}.buttonStyle(.plain).foregroundColor(muted)
    }else{mainAction("导出到 Figma","arrow.up.right"){m.go()}.frame(width:184)}
   }.padding(26)
  }
 }
 @ViewBuilder private var art:some View{
  if let image=m.images[m.index]{
   GeometryReader{g in
    let a=image.size.width/max(1,image.size.height)
    let width=min(g.size.width-52,(g.size.height-24)*a)*CGFloat(zoom)
    let height=width/a
    ScrollView([.horizontal,.vertical],showsIndicators:zoom>1){
     Group{
      if m.index==1,let url=m.job?.result{
       PrintView(url:url,index:m.boardNumber)
      }else{
       Image(nsImage:image).resizable().interpolation(.high).scaledToFit()
      }
     }.frame(width:width,height:height).background(Color.white)
      .shadow(color:ink.opacity(0.11),radius:7,y:3)
      .onTapGesture(count:2){zoom = zoom==1 ? 2:1}
      .frame(width:max(width+28,g.size.width),height:max(height+24,g.size.height))
    }.id(zoom)
   }
  }else{Image(systemName:"photo").font(.largeTitle).foregroundColor(muted).frame(maxWidth:.infinity,maxHeight:.infinity)}
 }
 private var preview:some View{
  ZStack{
   BoardField()
   VStack(spacing:0){
    HStack(spacing:7){
     Image(systemName:"number").font(.system(size:12,weight:.semibold))
     if m.boards.count>1{
      Picker("画板",selection:$m.boardNumber){
       ForEach(m.boards.indices,id:\.self){i in Text("\(i+1) / \(m.boards.count)   \(m.boards[i]["name"] as? String ?? "画板")").tag(i)}
      }.labelsHidden().frame(maxWidth:285).disabled(locked).onChange(of:m.boardNumber){_ in zoom=1;m.refreshBoard()}
     }else{
      Text(m.name).font(.system(size:13,weight:.medium)).lineLimit(1).truncationMode(.middle).help(m.stats)
     }
     if m.job == nil && !notes.isEmpty && !locked{
      Button{m.showReport=true}label:{Image(systemName:"info.circle")}
       .buttonStyle(.plain).help("原稿信息").accessibilityLabel("原稿信息")
     }
     Spacer(minLength:8)
    }.padding(.horizontal,24).frame(height:46).foregroundColor(muted)
    art
    HStack(spacing:5){
     if m.images[1] != nil{
      HStack(spacing:2){
       ForEach(0..<(m.images[2]==nil ? 2:3),id:\.self){i in
        let selected=m.index==i
        Button{m.index=i}label:{
         Text(["原稿","结果","差异"][i]).font(.system(size:12,weight:selected ? .semibold:.medium))
          .foregroundColor(selected ? .white:muted).frame(width:49,height:26)
          .background(selected ? accent:Color.clear,in:RoundedRectangle(cornerRadius:7))
          .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected:[])
       }
      }.padding(2).background(Color.white,in:RoundedRectangle(cornerRadius:9))
       .overlay(RoundedRectangle(cornerRadius:9).strokeBorder(line)).help(m.score)
     }else if let image=m.images[0],max(image.size.width,image.size.height)<600 || success{
      caption("原稿缩略图").help("原稿的预览分辨率较低。生成后可放大查看 AI 文件。")
     }
     Spacer()
     HStack(spacing:0){
      SoftIcon("minus","缩小"){zoom=max(1,zoom/2)}.disabled(zoom==1).opacity(zoom==1 ? 0.5:1)
      Button(zoom==1 ? "适应":"\(zoom)×"){zoom=1}.font(.system(size:12,weight:.medium)).monospacedDigit().buttonStyle(.plain).frame(width:42).help("适应窗口")
      SoftIcon("plus","放大"){zoom=min(8,zoom*2)}.disabled(zoom==8).opacity(zoom==8 ? 0.5:1)
     }.background(Color.white,in:RoundedRectangle(cornerRadius:9)).overlay(RoundedRectangle(cornerRadius:9).strokeBorder(line))
    }.frame(height:57).padding(.horizontal,22)
   }
  }
 }
 private func caption(_ s:String)->some View{
  Text(s).font(.system(size:12,weight:.medium)).foregroundColor(muted)
 }
 private var controls:some View{
  VStack(alignment:.leading,spacing:22){
   Button{m.editingCanvas=true}label:{
    VStack(alignment:.leading,spacing:7){
     caption(m.printMode ? "成品尺寸":"画板尺寸")
     HStack(spacing:7){
      Text(m.outputPage?.caption ?? "选择尺寸").font(.system(size:19,weight:.semibold)).monospacedDigit().minimumScaleFactor(0.65).lineLimit(1)
      Spacer(minLength:0)
      Image(systemName:"square.and.pencil").font(.system(size:15,weight:.medium)).foregroundColor(accent)
     }
     if m.printMode{Text("四边出血 3 mm").foregroundColor(muted).font(.system(size:12))}
    }.padding(.vertical,4).frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
   }.buttonStyle(.plain).foregroundColor(onSize ? accent:ink).onHover{onSize=$0}
    .help(m.stats+" · 等比缩放与单位换算").accessibilityLabel("调整画板尺寸").accessibilityValue(m.outputPage?.caption ?? "")
   Divider()
   VStack(alignment:.leading,spacing:10){
    if m.imageOnly{
     caption("高清整图")
     Label(m.imageInfo,systemImage:"photo").font(.system(size:14,weight:.medium))
     caption("每个画板一张 PNG")
    }else{
    caption("文字")
    HStack(spacing:3){
     ForEach([false,true],id:\.self){outline in
      let chosen=m.outline==outline
      Button{if m.outline != outline{m.outline=outline;m.changed()}}label:{
       Text(outline ? "转曲":"可编辑").font(.system(size:13,weight:chosen ? .semibold:.medium))
        .frame(maxWidth:.infinity).frame(height:29)
        .foregroundColor(chosen ? ink:muted)
        .background(chosen ? Color.white:Color.clear,in:RoundedRectangle(cornerRadius:7))
        .shadow(color:chosen ? .black.opacity(0.07):.clear,radius:1.5,y:1)
        .contentShape(Rectangle())
      }.buttonStyle(.plain).accessibilityAddTraits(chosen ? .isSelected:[])
       .help(outline ? "在导出的 AI 中将文字转为路径，无法继续改字":"保留可编辑的文字图层")
     }
    }.padding(3).background(table,in:RoundedRectangle(cornerRadius:9))
    if m.outline {caption("转曲后无法改字")}
    if let b=m.selectedBoard,let live=b["liveText"] as? Int,let total=b["sourceText"] as? Int,live<total{
     Button{m.showReport=true}label:{Label("\(total-live) 层文字已合并",systemImage:"exclamationmark.triangle")}.foregroundColor(.orange).buttonStyle(.plain)
    }
    }
   }
   VStack(alignment:.leading,spacing:10){
    caption("保存到")
    if let folder=m.sourceURL?.deletingLastPathComponent(){
     Menu{
      Button("原文件夹 · \(folder.lastPathComponent)"){if !m.alongside{m.alongside=true;m.changed()}}
      Button("生成时选择…"){if m.alongside{m.alongside=false;m.changed()}}
     }label:{
      Label(m.alongside ? "原文件夹":"生成时选择",systemImage:"folder")
     }.menuStyle(.borderlessButton).menuIndicator(.visible).padding(.horizontal,9).frame(height:34)
      .overlay(RoundedRectangle(cornerRadius:8).strokeBorder(line).allowsHitTesting(false))
      .help(m.alongside ? folder.path:"生成时选择路径")
    }else{
     Label("生成时选择",systemImage:"folder").foregroundColor(muted)
    }
   }
   VStack(alignment:.leading,spacing:12){
    Button{expanded.toggle()}label:{
     HStack(spacing:8){
      Image(systemName:"shippingbox").foregroundColor(muted)
      Text("交付选项").font(.system(size:13,weight:.medium))
      if m.packing{Text("ZIP").foregroundColor(accent).font(.system(size:10,weight:.bold))}
      Spacer()
      Image(systemName:expanded ? "chevron.up":"chevron.down").foregroundColor(muted).font(.system(size:10,weight:.medium))
     }.frame(height:25).contentShape(Rectangle())
    }.buttonStyle(.plain)
    if expanded{
     if !m.imageOnly{Toggle("打包字体",isOn:$m.includeFonts).onChange(of:m.includeFonts){_ in m.changed()}.help("可识别的 OFL 字体会随文件打包，其他字体列出名称。")}
     HStack{
      Toggle("附制作说明",isOn:$m.includeBrief).onChange(of:m.includeBrief){_ in m.changed()}
      Spacer()
      Button("编辑"){m.editingBrief=true}.foregroundColor(accent).buttonStyle(.plain).help("编辑、套用模板或复制制作说明")
     }
    }
   }.toggleStyle(.checkbox)
  }.font(.system(size:13)).disabled(locked)
 }
 private var briefWarning:String{
  if m.waiting{return "请在 Illustrator 中运行脚本"}
  if m.warning.contains("MRAP") || (isPartial && m.report.contains("MRAP")){
   return "部分样式未能写入，请重试"
  }
  if isPartial{return m.warning.components(separatedBy:"，").first?.replacingOccurrences(of:"ERROR · 错误: ",with:"") ?? "转换未完成"}
  return m.warning
 }
 @ViewBuilder private var feedback:some View{
  if !m.busy{
   if !m.warning.isEmpty{
    Button{m.showReport=true}label:{
     HStack(alignment:.top,spacing:8){
      Image(systemName:"exclamationmark.triangle.fill").foregroundColor(.orange)
      Text(briefWarning).lineLimit(3).multilineTextAlignment(.leading).frame(maxWidth:.infinity,alignment:.leading)
      Image(systemName:"chevron.right").foregroundColor(muted)
     }.padding(9).background(Color.orange.opacity(0.09),in:RoundedRectangle(cornerRadius:8))
    }.buttonStyle(.plain).help(m.warning).accessibilityLabel("查看问题详情")
   }else if success || m.manual{
    Button{m.showReport=true}label:{
     HStack(spacing:5){
      if success{
       Image(systemName:review != nil ? "exclamationmark.circle":"checkmark.circle.fill").foregroundColor(review != nil ? .orange:active)
       Text(review ?? "已生成").foregroundColor(review != nil ? ink:active).fontWeight(.medium)
      }else if m.manual{Text("手动脚本模式").foregroundColor(muted)}
      Spacer()
      Text("详情").foregroundColor(muted)
      Image(systemName:"chevron.right").font(.system(size:10)).foregroundColor(muted)
     }.frame(height:20).contentShape(Rectangle())
    }.buttonStyle(.plain).help("查看转换记录、字体和校样数据")
   }
  }
 }
 private var manualAction:some View{
  HStack{
   if let j=m.job{Button("显示脚本"){reveal(j.script)}.buttonStyle(LPButton(primary:true))}
   Spacer()
   Button("返回"){m.waiting=false;m.changed()}.buttonStyle(.plain)
  }
 }
 private var footer:some View{
  VStack(alignment:.leading,spacing:12){
   feedback
   if m.waiting{
    manualAction
   }else if success,let url=m.exported{
    HStack(spacing:9){
     mainAction("显示文件","folder"){reveal(url)}
     SoftIcon("arrow.clockwise","重新生成"){m.go()}
    }
   }else{
    if !m.warning.isEmpty,let j=m.job{
     HStack{
      Button("查看任务"){NSWorkspace.shared.open(j.dir)}.buttonStyle(.plain).foregroundColor(accent)
      if let url=m.exported{Spacer();Button("显示文件"){reveal(url)}.buttonStyle(.plain).foregroundColor(accent)}
     }
    }
    mainAction(isPartial ? "重试":m.packing ? "生成 AI 和 ZIP":m.imageOnly ? "生成整图 AI":m.outline ? "生成转曲 AI":"生成 AI",
               isPartial ? "arrow.clockwise":"arrow.up.right"){m.go()}
   }
  }.font(.system(size:12))
 }
 private var panel:some View{
  VStack(spacing:0){
   ScrollView{
    controls.padding(.top,24).padding(.bottom,10).padding(.horizontal,22)
   }
   footer.padding(.horizontal,22).padding(.bottom,22).padding(.top,9)
  }.frame(width:252).background(Color.white)
 }
 private var content:some View{
  Group{
   if m.showProof{ProofPanel().padding(24)}
   else if ready{
    HStack(spacing:0){
     preview
     Divider()
     panel
    }
   }else{empty}
  }.frame(maxWidth:.infinity,maxHeight:.infinity)
 }
 var body:some View{
  VStack(spacing:0){
   header
   Divider()
   content
  }.frame(minWidth:748,minHeight:540).background(Color.white).foregroundColor(ink).preferredColorScheme(.light)
   .overlay{if hover{RoundedRectangle(cornerRadius:10).strokeBorder(accent,lineWidth:3).allowsHitTesting(false)}}
   .onDrop(of:[UTType.fileURL.identifier],isTargeted:$hover){providers in
    guard let item=providers.first,!locked,!m.editingBrief,!m.editingCanvas else{return false}
    item.loadDataRepresentation(forTypeIdentifier:UTType.fileURL.identifier){data,_ in
     guard let d=data,let u=URL(dataRepresentation:d,relativeTo:nil) else{return}
     DispatchQueue.main.async{if !locked{m.receive(u);zoom=1}}
    };return true
   }
   .sheet(isPresented:$m.editingCanvas){CanvasEditor(m:m)}
   .sheet(isPresented:$m.editingBrief){BriefEditor(m:m)}
   .sheet(isPresented:$m.showReport){
    VStack(alignment:.leading,spacing:16){
     Text(m.job == nil && m.warning.isEmpty ? "原稿信息":"转换详情").font(.title2.bold())
     ScrollView{Text(reportText).frame(maxWidth:.infinity,alignment:.leading).textSelection(.enabled).lineSpacing(5)}
     HStack{Spacer();Button("完成"){m.showReport=false}.keyboardShortcut(.defaultAction)}
    }.padding(24).frame(width:510,height:390)
   }
   .onChange(of:m.sourceURL){_ in zoom=1}
   .onOpenURL{if !locked{m.receive($0)}}
   .onReceive(clock){_ in if m.waiting{m.check()}else if !m.showProof{m.checkHandoff()}}
   .alert("安装 Figma 插件",isPresented:$m.pluginHelp){Button("知道了"){} }message:{Text("在 Figma 的「插件 › 开发 › 从 manifest 导入插件」中选择刚刚定位的 manifest.json。")}
 }
}
#if !RENDER_LIGHT
@main struct LayerPortLight:App{
 @StateObject private var state=StateModel()
 var body:some Scene{
  Window("LayerPort",id:"main"){LightView(m:state)}.defaultSize(width:920,height:584).windowResizability(.contentMinSize)
 }
}
#endif
