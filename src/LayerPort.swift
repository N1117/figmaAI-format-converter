import SwiftUI
import UniformTypeIdentifiers

let ink=Color(red:0.113,green:0.105,blue:0.175)
let accent=Color(red:0.36,green:0.245,blue:0.88)
let pale=Color(red:0.956,green:0.95,blue:0.99)
let assets=Bundle.main.resourceURL!
func choose(_ directory:Bool=false,_ label:String="打开")->URL?{
 let p=NSOpenPanel();p.canChooseDirectories=directory;p.canChooseFiles = !directory;p.canCreateDirectories=directory;p.prompt=label
 return p.runModal() == .OK ? p.url:nil
}
final class StateModel:ObservableObject{
 @Published var showProof=false
 @Published var boardNumber=0
 @Published var sourceURL:URL?
 @Published var alongside=true
 @Published var extraFolder=UserDefaults.standard.url(forKey:"receiveFolder")
 @Published var autoReceive=UserDefaults.standard.object(forKey:"handoff") as? Bool ?? true {didSet{UserDefaults.standard.set(autoReceive,forKey:"handoff")}}
 let handoff=Handoff()
 private let receiver=DispatchQueue(label:"studio.ning.layerport.inbox",qos:.utility)
 private var scanning=false
 private var queued:(URL,Obj)?
 private var lastTicket:String?
 private var imageRequest:(ticket:String,expiry:Date)?
 private var receivedImageTicket:String?
 var imageOnly:Bool{incoming && input?["imageScale"] as? Int != nil}
 var imageInfo:String{
  guard let images=input?["assets"] as? [Obj],images.indices.contains(boardNumber),
        let w=images[boardNumber]["w"] as? Int,let h=images[boardNumber]["h"] as? Int else{return "PNG"}
  return "\(w) × \(h) px"
 }
 private func deliverImage(){
  guard let req=imageRequest,req.expiry>Date(),req.ticket==receivedImageTicket,req.ticket==lastTicket,
        imageOnly,autoReceive,!busy,!waiting,job==nil,sourceURL != nil else{return}
  imageRequest=nil;receivedImageTicket=nil
  if alongside && !manual && !packing && warning.isEmpty{go()}
 }
 @Published var reusable:ReusableAI?
 @Published var allowReuse=true
 var copying=false
 var startedAt=Date()
 var boards:[Obj]{input.map{pages($0)} ?? []}
 var selectedBoard:Obj?{boards.indices.contains(boardNumber) ? boards[boardNumber]:nil}
 var printEligible:Bool{!boards.isEmpty && boards.allSatisfy{PrintPlan($0) != nil}}
 private var canReceive:Bool{autoReceive && !busy && !waiting && !editingBrief && !editingCanvas && !showReport && NSApp.modalWindow==nil}
 func checkHandoff(){
  guard canReceive,!scanning else{return}
  if let item=queued{
   queued=nil
   if let id=item.1["handoff"] as? String,id==lastTicket{return}
   receive(item.0,parsed:item.1)
   NSApp.activate(ignoringOtherApps:true)
   if let w=NSApp.windows.first(where:{$0.title=="LayerPort"}){w.deminiaturize(nil);w.makeKeyAndOrderFront(nil)}
   deliverImage()
   return
  }
  scanning=true
  receiver.async{[weak self] in
   guard let self=self else{return}
   let hit=self.handoff.next(),denied=self.handoff.unreadable
   DispatchQueue.main.async{
    self.scanning=false
    if denied && self.input==nil && self.warning.isEmpty{self.warning="无法读取某个接收目录。你仍可拖入文件。"}
    if let hit=hit,self.autoReceive{self.queued=hit;self.checkHandoff()}
   }
  }
 }
 func refreshBoard(){
  images=[nil,nil,nil];index=0;score=""
  guard let b=selectedBoard,let data=try? pngData(b["ref"]) else{return}
  images[0]=NSImage(data:data)
  guard incoming,let j=job,FileManager.default.fileExists(atPath:j.result.path) else{return}
  do{
   let pair=try renderPage(j.result,boardNumber,reference:data)
   images[1]=pair.0;images[2]=pair.1.image;index=1
   let prefix=boards.count>1 ? "第 \(boardNumber+1) 页 · ":""
   score=prefix+(printMode && warning.isEmpty ? "出血复核通过  ·  ":"")+pair.1.score
  }catch{score=error.localizedDescription}
 }
 @Published var incoming=true
 @Published var input:Obj?
 @Published var images:[NSImage?]=[nil,nil,nil]
 @Published var index=0
 @Published var job:Job?
 @Published var busy=false
 @Published var warning=""
 @Published var report=""
 @Published var score=""
 @Published var manual=false
 @Published var canvas=CanvasOptions()
 @Published var editingCanvas=false
 var printMode:Bool{canvas.bleed}
 var outputPage:CanvasPage?{selectedBoard.flatMap{try? canvas.page($0,at:boardNumber)}}
 @Published var outline=false
 @Published var includeFonts=false
 @Published var includeBrief=false
 @Published var briefs=BriefLibrary.read(){didSet{briefs.persist()}}
 @Published var editingBrief=false
 @Published var copied=false
 @Published var exported:URL?
 var spec:String{
  let layout=canvas.summary(boards)
  return briefs.last.render(name:input == nil ? "印刷品":name,size:layout,outline:outline,imageOnly:imageOnly)
 }
 var packing:Bool{includeBrief || (includeFonts && !imageOnly)}
 func copySpec(){
  let clip=NSPasteboard.general;clip.clearContents()
  copied=clip.setString(spec,forType:.string)
  DispatchQueue.main.asyncAfter(deadline:.now()+1.8){self.copied=false}
 }
 func changed(){
  if !busy && !waiting && job != nil{score="";job=nil;index=0;images[1]=nil;images[2]=nil;exported=nil;warning=""}
 }
 var plan:PrintPlan?{PrintPlan(selectedBoard)}
 var printSummary:String{
  guard incoming else{return "本机处理   ·   Illustrator → Figma"}
  if let p=outputPage{return (printMode ? "成品 ":"输出 ")+p.caption+(printMode ? "  ·  四边出血 3 mm":"  ·  无出血")+"  ·  RGB"}
  return "本机处理   ·   默认 1 px = 1 pt   ·   RGB"
 }
 @Published var pluginHelp=false
 @Published var showReport=false
 @Published var waiting=false
 var name:String{input?["name"] as? String ?? (incoming ? "尚未导入画框":"Illustrator 当前画板")}
 var stats:String{
  if let d=selectedBoard{ return (boards.count>1 ? "\(boards.count) 个画板  ·  ":"")+String(format:"%.1f × %.1f  ·  %@",d["w"] as? Double ?? 0,d["h"] as? Double ?? 0,incoming ? "px":"pt") }
  return incoming ? "用插件导出一个画框":"请先在 AI 中选中目标画板"
 }
 func reset(){
  receivedImageTicket=nil
  reusable=nil;copying=false;sourceURL=nil;boardNumber=0;job=nil;report="";score="";images=[nil,nil,nil];index=0;warning="";input=nil;waiting=false;canvas=CanvasOptions();exported=nil
 }
 func receive(_ url:URL,parsed:Obj?=nil){
  if !url.isFileURL{
   if autoReceive{
    receiver.async{[handoff] in handoff.wake(url)}
    if url.scheme=="layerport",url.host=="image",url.path.range(of:"^/lp7-[0-9a-f]{32}$",options:.regularExpression) != nil{
     imageRequest=(url.lastPathComponent,Date().addingTimeInterval(300))
     deliverImage()
    }
   }
   return
  }
  guard !busy,!editingCanvas else{return}
  do{
   let raw=try parsed ?? loadDoc(url)
   let d=raw["imageScale"] == nil ? raw:try imageDocument(raw)
   lastTicket=raw["handoff"] as? String
   if let ticket=lastTicket{receiver.async{[handoff] in handoff.mark(["handoff":ticket])}}
   reset();showProof=false;incoming=d["source"] as? String=="figma";input=d
   if incoming && !url.path.hasPrefix(assets.path+"/"){sourceURL=url}
   if imageOnly && parsed != nil && raw["generator"] as? String=="LayerPort 0.9.2"{receivedImageTicket=lastTicket}
   canvas.bleed = !imageOnly && printEligible && boards.allSatisfy{PrintPlan($0)?.standard != nil}
   refreshBoard()
   report=(d["notes"] as? [String] ?? []).joined(separator:"\n")
   if incoming,d["sourceText"]==nil,(report.contains("裁切或蒙版组") || report.contains("文字填充")){
    warning="旧文件已合并部分文字。请用新版 Figma 插件重新导出。"
   }
   if !incoming{warning="来自 Illustrator 的文件已就绪。请在 Figma 插件点「从 Illustrator 导入」。"}
  }catch{warning=error.localizedDescription}
 }
 func plugin(){
  do{
   let fm=FileManager.default
   let root=try fm.url(for:.applicationSupportDirectory,in:.userDomainMask,appropriateFor:nil,create:true).child("LayerPort")
   try fm.createDirectory(at:root,withIntermediateDirectories:true)
   let folder=root.child("Figma-0.9.2")
   if !fm.fileExists(atPath:folder.path){try fm.copyItem(at:assets.child("plugin"),to:folder)}
   NSWorkspace.shared.activateFileViewerSelecting([folder.child("manifest.json")])
   pluginHelp=true
  }catch{warning=error.localizedDescription}
 }
 func go(){
  if incoming && input==nil{if let u=choose(){receive(u)};return}
  let defaultFolder=incoming && alongside ? sourceURL?.deletingLastPathComponent():nil
  guard let out=defaultFolder ?? choose(true,"保存到此文件夹") else{return}
  startedAt=Date()
  let curves=incoming && outline && !imageOnly
  let finalURL=Delivery.destination(at:out,name:name,printPlan:printMode && boards.count==1 ? plan:nil,outline:curves,incoming:incoming,imageOnly:imageOnly)
  exported=nil
  warning="";busy=true;waiting=false;score="";index=0;images[1]=nil;images[2]=nil;job=nil
  let d=incoming ? input:nil
  let sizing=incoming ? canvas:CanvasOptions()
  let automated = !manual
  let cached = (incoming && !manual && allowReuse) ? reusable:nil
  copying=false
  if !incoming{images[0]=nil;input=nil;report=""}
  DispatchQueue.global(qos:.userInitiated).async{
   do{
    if let cached=cached,let duplicate=try cached.duplicate(into:finalURL,folder:Delivery.workingDirectory(),canvas:sizing,outline:curves){
     DispatchQueue.main.async{
      self.job=duplicate;self.busy=false;self.copying=true;self.check()
      if !self.packing{NSWorkspace.shared.open(duplicate.result)}
     }
     return
    }
    let j=try prepare(d,dir:Delivery.workingDirectory(),template:assets.child("bridge.jsx"),outline:curves,destination:finalURL,canvas:sizing,automated:automated)
    DispatchQueue.main.async{
     self.job=j;self.busy=false
     if self.manual{self.fallback("")}else{self.automate(j)}
    }
   }catch{DispatchQueue.main.async{self.busy=false;self.warning=error.localizedDescription}}
  }
 }
 func fallback(_ reason:String){
  busy=false;waiting=true
  warning=reason+"请在 AI 的「文件 › 脚本 › 其他脚本」中选择 LayerPort.jsx。"
  if let j=job{NSWorkspace.shared.activateFileViewerSelecting([j.script])}
 }
 func automate(_ j:Job){
  guard let ai=NSWorkspace.shared.urlForApplication(withBundleIdentifier:"com.adobe.illustrator") else{fallback("未定位到 Illustrator。");return}
  busy=true
  NSWorkspace.shared.openApplication(at:ai,configuration:.init()){_,err in
   DispatchQueue.main.async{
    if err != nil{self.fallback("无法启动 Illustrator。");return}
    // Apple events are sent on the main thread through NSAppleScript.
    var e:NSDictionary?
    _=NSAppleScript(source:j.command)?.executeAndReturnError(&e)
    self.busy=false
    if !self.check(){ self.fallback("自动连接未完成。") }
   }
  }
 }
 @discardableResult func check()->Bool{
  guard let j=job,let msg=try? String(contentsOf:j.report,encoding:.utf8) else{return false}
  let lines=msg.trimmingCharacters(in:CharacterSet(charactersIn:"\u{feff}")).components(separatedBy:CharacterSet.newlines).filter{!$0.isEmpty}
  report=lines.dropFirst().joined(separator:"\n");waiting=false
  guard lines.first=="OK",FileManager.default.fileExists(atPath:j.result.path) else{
   warning=lines.first=="OK" ? "未写入文件，请查看转换记录。":(lines.first ?? "未写入文件")
   NSApp.activate(ignoringOtherApps:true)
   return true
  }
  warning=""
  if !incoming{ receiveExport(j) }
  else{
   do{
    guard let pdf=CGPDFDocument(j.result as CFURL),pdf.numberOfPages==boards.count else{throw Issue("输出画板数量与源文件不符。")}
    let output=try canvas.resolve(boards)
    for (i,p) in output.enumerated(){try p.verify(pdf,at:i+1)}
    report="已核对 \(boards.count) 个画板的尺寸"+(printMode ? "和四边 3 mm 出血":"")+"\n"+report
   }catch{warning=error.localizedDescription}
   refreshBoard()
  }
  if incoming && !copying && warning.isEmpty{reusable=ReusableAI(j,canvas:canvas,outline:outline && !imageOnly,report:lines.joined(separator:"\n"))}
  var reveal=j.result
  if incoming && packing && warning.isEmpty{
   do{
    let pack=try Delivery.bundle(ai:j.result,jobDir:j.dir,spec:includeBrief ? spec:nil,fonts:includeFonts && !imageOnly,license:assets.child("OFL.txt"))
    reveal=pack.file
    report="供应商包已生成 · 字体文件 \(pack.included) 个\n"+report
    if !pack.skipped.isEmpty{
     warning="部分字体仅列出名称，详情见字体清单。"
     report="未附字体文件 · "+pack.skipped.joined(separator:"、")+"\n"+report
    }
   }catch{warning="AI 已保存，交付包生成失败。"+error.localizedDescription}
  }
  exported=reveal
  if warning.isEmpty || reveal != j.result{Delivery.cleanup(j.dir)}
  report=String(format:"转换用时 %.2f 秒\n",Date().timeIntervalSince(startedAt))+report
  if !incoming || packing{NSWorkspace.shared.activateFileViewerSelecting([reveal])}
  else{NSApp.activate(ignoringOtherApps:true)}
  return true
 }
 func receiveExport(_ j:Job){
  if let d=try? loadDoc(j.result){input=d;images[0]=NSImage(contentsOf:j.dir.child("source.png"))}
  score="在 Figma 插件内导入 Figma.layerport"
 }
 var done:Bool{job != nil && !waiting && !busy && !score.isEmpty}
}

struct LPButton:ButtonStyle{
 var primary=false
 func makeBody(configuration:Configuration)->some View{
  configuration.label.font(.system(size:13,weight:.semibold)).padding(.horizontal,13).frame(height:36)
   .foregroundColor(primary ? .white:accent).background(primary ? accent:pale,in:RoundedRectangle(cornerRadius:9)).opacity(configuration.isPressed ? 0.68:1)
 }
}
#if !LIGHT_UI
struct MainView:View{
 @StateObject var m=StateModel()
 @State var over=false
 let clock=Timer.publish(every:1.5,on:.main,in:.common).autoconnect()
 var body:some View{
  VStack(spacing:20){
   HStack(spacing:11){
    Image(systemName:"square.3.layers.3d").font(.system(size:20,weight:.bold)).foregroundStyle(.white).frame(width:39,height:39).background(accent.gradient,in:RoundedRectangle(cornerRadius:11))
    Text("LayerPort").font(.system(size:23,weight:.bold,design:.rounded))
    Text("0.8.1  BETA").font(.system(size:10,weight:.bold)).foregroundColor(accent).padding(5).background(pale,in:Capsule())
    Spacer()
    Toggle("自动接收",isOn:$m.autoReceive).toggleStyle(.checkbox).help("接收桌面、下载和指定目录的新 LayerPort 0.7 / 0.8 交换文件")
    if m.autoReceive{
     HStack(spacing:8){
      Button(m.extraFolder?.lastPathComponent ?? "接收目录…"){if let u=choose(true,"同时接收此文件夹"){UserDefaults.standard.set(u,forKey:"receiveFolder");m.extraFolder=u}}
      if m.extraFolder != nil{Button("还原"){UserDefaults.standard.removeObject(forKey:"receiveFolder");m.extraFolder=nil}.help("仅接收桌面和下载文件夹")}
     }.lineLimit(1).frame(maxWidth:145).buttonStyle(.plain).foregroundColor(accent)
    }
    if m.showProof{Text("本机处理").font(.system(size:12)).foregroundColor(.secondary)}else{Button("安装 LayerPort 插件"){m.plugin()}.buttonStyle(LPButton())}
   }
   HStack(spacing:6){
    ForEach([true,false],id:\.self){ forward in
     Button{m.showProof=false;if m.incoming != forward{m.reset();m.incoming=forward}}label:{
      Text(forward ? "Figma   →   Illustrator":"Illustrator   →   Figma").font(.system(size:14,weight:.semibold)).frame(maxWidth:.infinity).frame(height:38)
       .background(!m.showProof && m.incoming==forward ? Color.white:.clear,in:RoundedRectangle(cornerRadius:8)).foregroundColor(!m.showProof && m.incoming==forward ? ink:.secondary)
     }.buttonStyle(.plain)
    }
    Button{m.showProof=true}label:{
     Text("校样对比").font(.system(size:14,weight:.semibold)).frame(maxWidth:.infinity).frame(height:38).background(m.showProof ? Color.white:.clear,in:RoundedRectangle(cornerRadius:8)).foregroundColor(m.showProof ? ink:.secondary)
    }.buttonStyle(.plain)
   }.padding(4).background(Color.black.opacity(0.045),in:RoundedRectangle(cornerRadius:11)).disabled(m.busy)
   if m.showProof{ProofPanel()}else{
   HStack(spacing:22){
    preview
    VStack(alignment:.leading,spacing:10){
     Text(m.incoming ? "FIGMA  /  SOURCE":"ILLUSTRATOR  /  SOURCE").font(.system(size:10,weight:.bold)).tracking(1.4).foregroundColor(accent)
     Text(m.name).lineLimit(2).font(.system(size:18,weight:.bold))
     Text(m.stats).foregroundColor(.secondary).font(.system(size:12))
     Divider()
     if m.incoming{
      if let source=m.input?["sourceText"] as? Int,let live=m.input?["liveText"] as? Int{
       Label("原生文字 \(live) / \(source) 层",systemImage:"textformat").foregroundColor(live==source ? ink:.orange)
      }else{Label("文字优先保留为文本框",systemImage:"textformat")}
      if let page=m.outputPage {
       HStack{
        Label("画板尺寸",systemImage:"ruler").fontWeight(.semibold)
        Spacer()
        Button("调整尺寸…"){m.editingCanvas=true}.buttonStyle(.plain).foregroundColor(accent).disabled(m.busy || m.waiting)
       }
       Text(page.caption).font(.system(size:15,weight:.semibold)).monospacedDigit().foregroundColor(accent).lineLimit(1).minimumScaleFactor(0.8)
       Text(m.printMode ? "原稿含四边各 3 mm 出血  ·  10 px/mm":"等比缩放至 "+CanvasUnit.number(page.scale*100,places:3)+"%  ·  无出血").font(.system(size:12)).foregroundColor(.secondary)
      }else{
       Label("自动保留原图和剪贴蒙版",systemImage:"rectangle.dashed")
       Label("导入后可调整画板尺寸和单位",systemImage:"ruler")
      }
      Divider()
      VStack(alignment:.leading,spacing:10){
       HStack{Text("供应商交付").font(.system(size:14,weight:.semibold));Spacer();Label("图片内嵌",systemImage:"checkmark.circle.fill").font(.system(size:11)).foregroundColor(.teal)}
       HStack(spacing:22){
        Toggle("文字转曲",isOn:$m.outline).onChange(of:m.outline){_ in m.changed()}
        Toggle("打包字体",isOn:$m.includeFonts).onChange(of:m.includeFonts){_ in m.changed()}
       }
       Text(m.outline ? "转曲后无法改字，Figma 原稿保持不变。":"保留可编辑文字。").font(.system(size:12)).foregroundColor(.secondary)
       if m.includeFonts{Text("自动附带可识别的 OFL 字体，其他字体列出名称。").font(.system(size:11)).foregroundColor(.secondary).fixedSize(horizontal:false,vertical:true)}
       Toggle("附制作说明",isOn:$m.includeBrief).onChange(of:m.includeBrief){_ in m.changed()}
       HStack{
        Button("填写制作说明"){m.editingBrief=true}.buttonStyle(LPButton())
        Button(m.copied ? "已复制":"复制说明"){m.copySpec()}.buttonStyle(LPButton())
       }
       Text(m.packing ? "输出 AI 和供应商 ZIP，压缩包内含 AI。":"仅输出一个 AI，无需另发图片。").font(.system(size:11)).foregroundColor(.secondary)
      }.toggleStyle(.checkbox).disabled(m.busy || m.waiting)
     }else{
      Text("导出当前画板的可见对象。\n在 Figma 中打开插件，选择\n「从 Illustrator 导入」。").lineSpacing(5)
     }
     Spacer(minLength:3)
     if !m.report.isEmpty{Button("查看转换记录  ↗"){m.showReport=true}.buttonStyle(.plain).foregroundColor(accent)}
     if let prior=m.reusable,prior.outline==m.outline,prior.canvas==m.canvas && !m.manual{
      Toggle("未改稿时复用已核验的 AI",isOn:$m.allowReuse).toggleStyle(.checkbox).disabled(m.busy || m.waiting)
     }
     if m.incoming && m.sourceURL != nil{Toggle("AI 存在交换文件旁边",isOn:$m.alongside).toggleStyle(.checkbox).disabled(m.busy || m.waiting)}
     Toggle("手动运行 AI 脚本",isOn:$m.manual).toggleStyle(.checkbox).disabled(m.busy)
     Button{m.go()}label:{Text(m.busy ? "正在处理…":m.incoming ? (m.input==nil ? "选择交换文件":m.packing ? "生成 AI 和供应商包":m.outline ? "生成转曲 AI":"生成可编辑 AI"):"导出当前画板").frame(maxWidth:.infinity)}.buttonStyle(LPButton(primary:true)).disabled(m.busy)
    }.font(.system(size:13)).frame(width:282)
   }
   Divider()
   HStack{
    Circle().fill(m.warning.isEmpty ? Color.teal:Color.orange).frame(width:7,height:7)
    Text(!m.warning.isEmpty ? m.warning:m.done ? m.score:m.busy ? "请留意 Illustrator 的提示，转换中请勿切换画板。":m.printSummary).font(.system(size:12)).foregroundColor(.secondary).lineLimit(3).textSelection(.enabled)
    Spacer()
    if let u=m.exported{Button("显示交付文件"){NSWorkspace.shared.activateFileViewerSelecting([u])}.buttonStyle(.plain).foregroundColor(accent)}
    else if let j=m.job,!m.busy{Button("查看任务"){NSWorkspace.shared.open(j.dir)}.buttonStyle(.plain).foregroundColor(accent)}
   }.frame(minHeight:32)
   }
  }.padding(24).frame(minWidth:830,minHeight:690).background(Color.white).foregroundColor(ink).preferredColorScheme(.light)
   .sheet(isPresented:$m.editingCanvas){CanvasEditor(m:m)}
   .sheet(isPresented:$m.editingBrief){BriefEditor(m:m)}
   .onOpenURL{m.receive($0)}.onReceive(clock){_ in if m.waiting{m.check()}else{m.checkHandoff()}}
   .alert("一次性导入 Figma 插件",isPresented:$m.pluginHelp){Button("知道了"){} }message:{Text("在 Figma 桌面端打开一个设计文件。进入「插件 › 开发 › 从 manifest 导入插件」，选取 Finder 中的 manifest.json。之后即可运行 LayerPort。")}
   .sheet(isPresented:$m.showReport){VStack(alignment:.leading){Text("转换记录").font(.title2.bold());ScrollView{Text(m.report).frame(maxWidth:.infinity,alignment:.leading).textSelection(.enabled).lineSpacing(5)};Button("关闭"){m.showReport=false}.buttonStyle(LPButton())}.padding(24).frame(width:480,height:360)}
 }
 var preview:some View{
  VStack(spacing:14){
   if m.boards.count>1 {
    Picker("预览画板",selection:$m.boardNumber){
     ForEach(m.boards.indices,id:\.self){i in Text("\(i+1) / \(m.boards.count)   "+(m.boards[i]["name"] as? String ?? "画板")).tag(i)}
    }.disabled(m.busy || m.waiting).onChange(of:m.boardNumber){_ in m.refreshBoard()}
   }
   if let im=m.images[m.index]{
    Image(nsImage:im).resizable().interpolation(.high).scaledToFit().frame(maxWidth:.infinity,maxHeight:.infinity)
    HStack{
     if m.images[1] != nil{
      Picker("",selection:$m.index){Text("原稿").tag(0);Text("结果").tag(1);if m.images[2] != nil{Text("差异").tag(2)}}.labelsHidden().pickerStyle(.segmented).frame(width:196)
     }
     Spacer()
     if m.incoming{Button("更换文件"){if let u=choose(){m.receive(u)}}.buttonStyle(.plain).foregroundColor(accent).disabled(m.busy)}
    }
   }else{
    Spacer()
    Image(systemName:m.incoming ? "square.and.arrow.down.on.square":"square.dashed.inset.filled").font(.system(size:44,weight:.light)).foregroundColor(accent)
    Text(m.incoming ? "拖入 .layerport 文件":"读取 Illustrator 当前画板").font(.system(size:19,weight:.semibold))
    Text(m.incoming ? "在 Figma 中用 LayerPort 导出画框\n保存到桌面或下载文件夹后自动接收":"打开需要转换的 AI 文件\n选择目标画板后，点击右侧导出").multilineTextAlignment(.center).lineSpacing(5).foregroundColor(.secondary)
    if m.incoming{Button("载入示例"){m.receive(assets.child("Demo.layerport"))}.buttonStyle(LPButton()).disabled(m.busy)}
    Spacer()
   }
  }.padding(18).frame(maxWidth:.infinity,maxHeight:.infinity).background(pale.opacity(over ? 1:0.52),in:RoundedRectangle(cornerRadius:15))
   .overlay(RoundedRectangle(cornerRadius:15).strokeBorder(accent.opacity(over ? 1:0.26),style:StrokeStyle(lineWidth:1,dash:[5,5])))
   .onDrop(of:[UTType.fileURL.identifier],isTargeted:$over){providers in
    guard let item=providers.first,!m.busy else{return false}
    item.loadDataRepresentation(forTypeIdentifier:UTType.fileURL.identifier){d,_ in if let d=d,let u=URL(dataRepresentation:d,relativeTo:nil){DispatchQueue.main.async{m.receive(u)}}};return true
   }
 }
}
@main struct LayerPortApp:App{
 var body:some Scene{Window("LayerPort",id:"main"){MainView()}.defaultSize(width:910,height:740).windowResizability(.contentMinSize)}
}
#endif
