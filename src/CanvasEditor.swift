import SwiftUI

struct CanvasEditor:View {
 @ObservedObject var m:StateModel
 private enum Mode{case custom,units,bleed}
 @State private var mode=Mode.units
 @State private var mapping=UnitMapping.pixel
 @State private var unit=CanvasUnit.px
 @State private var widthText=""
 @State private var heightText=""
 @State private var widthPt:Double?
 @State private var batch=true
 private var w:Double{m.selectedBoard?["w"] as? Double ?? 1}
 private var h:Double{m.selectedBoard?["h"] as? Double ?? 1}
 private var ratio:Double{w/h}
 private var matches:Int{
  guard let current=m.selectedBoard else{return 0}
  return m.boards.filter{CanvasOptions.sameRatio($0,current)}.count
 }
 private var draft:CanvasOptions?{
  var settings=m.canvas
  switch mode{
  case .bleed:settings.bleed=true
  case .units:settings.set(.mapping(mapping),at:m.boardNumber,in:m.boards,batch:batch)
  case .custom:
   guard let widthPt=widthPt else{return nil}
   settings.set(.width(points:widthPt,unit:unit),at:m.boardNumber,in:m.boards,batch:batch)
  }
  return settings
 }
 private var problem:String?{
  do{
   guard let settings=draft else{return "请输入大于 0 的宽度或高度。"}
   _=try settings.resolve(m.boards)
   return nil
  }catch{return error.localizedDescription}
 }
 private func showDimensions(_ width:Double,_ u:CanvasUnit){
  widthPt=width;unit=u
  widthText=CanvasUnit.number(width/u.points,places:6)
  heightText=CanvasUnit.number(width/ratio/u.points,places:6)
 }
 private func field(_ isWidth:Bool)->Binding<String>{
  Binding(get:{isWidth ? widthText:heightText},set:{text in
   if isWidth{widthText=text}else{heightText=text}
   let raw=text.trimmingCharacters(in:.whitespacesAndNewlines).replacingOccurrences(of:",",with:".").replacingOccurrences(of:"，",with:".")
   guard let n=Double(raw),n.isFinite,n>0,n<1e8 else{
    widthPt=nil
    if isWidth{heightText=""}else{widthText=""}
    return
   }
   widthPt=n*unit.points*(isWidth ? 1:ratio)
   if isWidth{heightText=CanvasUnit.number(n/ratio,places:6)}else{widthText=CanvasUnit.number(n*ratio,places:6)}
  })
 }
 private func load(){
  switch m.canvas.choice(m.boardNumber){
  case .mapping(let map):mapping=map;showDimensions(w*map.points,map.unit);mode = .units
  case .width(let points,let u):showDimensions(points,u);mode = .custom
  }
  if m.canvas.bleed{mode = .bleed}
  batch=m.canvas.choices.isEmpty || m.boards.indices.allSatisfy{m.canvas.choice($0)==m.canvas.choice(m.boardNumber)}
 }
 var body:some View{
  VStack(alignment:.leading,spacing:17){
   HStack{
    VStack(alignment:.leading,spacing:5){
     Text("画板尺寸").font(.system(size:21,weight:.bold))
     Text(m.selectedBoard?["name"] as? String ?? "Figma 画框").lineLimit(1).truncationMode(.middle).foregroundColor(.secondary)
    }
    Spacer()
    Text(CanvasUnit.px.dimensions(w,h)).monospacedDigit().foregroundColor(.secondary)
   }
   Picker("设置方式",selection:$mode){
    Text("指定尺寸").tag(Mode.custom)
    Text("单位换算").tag(Mode.units)
    if m.printEligible{Text("原稿含出血").tag(Mode.bleed)}
   }.labelsHidden().pickerStyle(.segmented)
   VStack(alignment:.leading,spacing:10){
    switch mode {
    case .custom:
     HStack(spacing:10){
      Text("宽")
      TextField("宽度",text:field(true)).accessibilityLabel("画板宽度")
      Image(systemName:"link").foregroundColor(accent).help("锁定原稿比例")
      Text("高")
      TextField("高度",text:field(false)).accessibilityLabel("画板高度")
      Picker("尺寸单位",selection:Binding(get:{unit},set:{u in if let value=widthPt{showDimensions(value,u)}else{unit=u}})){
       ForEach(CanvasUnit.allCases,id:\.self){u in Text(u.rawValue).tag(u)}
      }.labelsHidden().frame(width:77)
     }.textFieldStyle(.roundedBorder).monospacedDigit()
     Text("宽高按原稿比例联动。切换单位时保持实际尺寸。").font(.system(size:12)).foregroundColor(.secondary)
    case .units:
     HStack(spacing:10){
      Text("原稿 1 pt（Figma 1 px）  =").fontWeight(.medium)
      Picker("输出单位",selection:$mapping){
       ForEach(UnitMapping.allCases,id:\.self){u in Text(u.rawValue).tag(u)}
      }.labelsHidden().frame(width:130).onChange(of:mapping){v in showDimensions(w*v.points,v.unit)}
     }
     Text("按原稿的数值换算。选 1 mm 时，800 px 将输出为 800 mm。").font(.system(size:12)).foregroundColor(.secondary)
    case .bleed:
     Text("原稿已包含四边各 3 mm 出血").fontWeight(.semibold)
     Text("固定按 10 px = 1 mm 换算，四边各 30 px 作为出血。整份 AI 共用此设置。").font(.system(size:12)).foregroundColor(.secondary).fixedSize(horizontal:false,vertical:true)
    }
   }.frame(maxWidth:.infinity,minHeight:62,alignment:.leading)
   if mode != .bleed && m.boards.count>1 {
    Picker("应用范围",selection:$batch){
     Text("仅当前画板").tag(false)
     Text(mode == .custom ? "同比例画板（\(matches) 个）":"全部画板（\(m.boards.count) 个）").tag(true)
    }.pickerStyle(.segmented)
    if m.canvas.bleed{Text("应用后，所有画板将退出 3 mm 出血模式。").font(.caption).foregroundColor(.orange)}
   }
   VStack(alignment:.leading,spacing:7){
    if let reason=problem {
     Label(reason,systemImage:"exclamationmark.triangle").font(.system(size:13,weight:.medium)).foregroundColor(.orange).fixedSize(horizontal:false,vertical:true)
    }else if let board=m.selectedBoard,let page=try? draft?.page(board,at:m.boardNumber){
     HStack{
      Text(mode == .bleed ? "成品画板":"输出画板").foregroundColor(.secondary)
      Spacer()
      Text(page.caption).font(.system(size:17,weight:.semibold)).monospacedDigit().foregroundColor(accent)
     }
     Text("缩放至 \(CanvasUnit.number(page.scale*100,places:3))%   ·   文字、描边、图片和蒙版同步缩放")
      .font(.system(size:12)).foregroundColor(.secondary)
    }
   }.padding(15).frame(maxWidth:.infinity,minHeight:78,alignment:.leading).background(pale,in:RoundedRectangle(cornerRadius:10))
   HStack(spacing:18){
    Button("恢复原尺寸"){mapping = .pixel;mode = .units;showDimensions(w,.px);batch=false}.buttonStyle(.plain).foregroundColor(accent)
    Spacer()
    Button("取消"){m.editingCanvas=false}.keyboardShortcut(.cancelAction)
    Button("应用"){
     guard let settings=draft,problem==nil else{return}
     if m.canvas != settings{m.canvas=settings;m.changed()}
     m.editingCanvas=false
    }.keyboardShortcut(.defaultAction).disabled(problem != nil)
   }
  }.padding(24).frame(width:524).preferredColorScheme(.light).onAppear{load()}
 }
}
