import Foundation
import CoreGraphics

// A unit mapping changes the design scale. The unit beside a width or height
// only changes the notation for the same physical size.
enum CanvasUnit:String,CaseIterable {
 case mm,cm,px,pt
 var points:Double {
  switch self {case .px,.pt:return 1;case .mm:return PrintPlan.pointsPerMM;case .cm:return 10*PrintPlan.pointsPerMM}
 }
 static func number(_ value:Double,places:Int=4)->String{
  let s=String(format:"%.*f",locale:Locale(identifier:"en_US_POSIX"),places,value)
  return s.replacingOccurrences(of:"\\.?0+$",with:"",options:.regularExpression)
 }
 func dimensions(_ w:Double,_ h:Double)->String{
  Self.number(w/points)+" × "+Self.number(h/points)+" "+rawValue
 }
}
enum UnitMapping:String,CaseIterable {
 case pixel="1 px",mm="1 mm",cm="1 cm",tenthMM="0.1 mm"
 var unit:CanvasUnit {
  switch self {case .pixel:return .px;case .cm:return .cm;case .mm,.tenthMM:return .mm}
 }
 var points:Double{unit.points * (self == .tenthMM ? 0.1:1)}
}
enum CanvasChoice:Equatable {
 case mapping(UnitMapping)
 case width(points:Double,unit:CanvasUnit)
 static let original=CanvasChoice.mapping(.pixel)
}
struct CanvasPage{
 let width:Double,height:Double,scale:Double,unit:CanvasUnit
 let printPlan:PrintPlan?
 var caption:String{printPlan?.description ?? unit.dimensions(width,height)}
 var outerWidth:Double{width+(printPlan==nil ? 0:6*PrintPlan.pointsPerMM)}
 var outerHeight:Double{height+(printPlan==nil ? 0:6*PrintPlan.pointsPerMM)}
 func verify(_ pdf:CGPDFDocument,at index:Int)throws{
  guard let page=pdf.page(at:index) else{throw Issue("找不到第 \(index) 个画板。")}
  let rect=page.getBoxRect(.trimBox),outer=page.getBoxRect(.bleedBox)
  let margins=[rect.minX-outer.minX,rect.minY-outer.minY,outer.maxX-rect.maxX,outer.maxY-rect.maxY]
  let extra=printPlan == nil ? 0:3*PrintPlan.pointsPerMM
  guard abs(rect.width-width)<0.03,abs(rect.height-height)<0.03,margins.allSatisfy({abs($0-extra)<0.03}) else{
   throw Issue("第 \(index) 页尺寸或出血不符。请核对目标尺寸 \(caption)。")
  }
 }
}
struct CanvasOptions:Equatable {
 var bleed=false
 var choices=[Int:CanvasChoice]()
 func choice(_ index:Int)->CanvasChoice{choices[index] ?? .original}
 static func sameRatio(_ a:Obj,_ b:Obj)->Bool{
  guard let w=a["w"] as? Double,let h=a["h"] as? Double,let x=b["w"] as? Double,let y=b["h"] as? Double else{return false}
  return abs(w*y-h*x)<=max(w*y,h*x)*0.00001
 }
 mutating func set(_ value:CanvasChoice,at index:Int,in boards:[Obj],batch:Bool){
  guard boards.indices.contains(index) else{return}
  bleed=false
  for i in boards.indices where i==index || batch{
   if i != index,case .width=value,!Self.sameRatio(boards[i],boards[index]){continue}
   choices[i]=value == .original ? nil:value
  }
 }
 func page(_ b:Obj,at i:Int)throws->CanvasPage{
  guard let w=b["w"] as? Double,let h=b["h"] as? Double,w>0,h>0 else{throw Issue("画框宽高无效。")}
  if bleed{
   guard let p=PrintPlan(b) else{throw Issue("第 \(i+1) 页太小，扣除出血后不足 1 mm。")}
   return CanvasPage(width:p.widthMM*PrintPlan.pointsPerMM,height:p.heightMM*PrintPlan.pointsPerMM,
    scale:PrintPlan.pointsPerMM/PrintPlan.pxPerMM,unit:.mm,printPlan:p)
  }
  let s:Double,u:CanvasUnit
  switch choice(i){
  case .mapping(let m):s=m.points;u=m.unit
  case .width(let points,let unit):s=points/w;u=unit
  }
  let x=w*s,y=h*s
  guard x.isFinite,y.isFinite,min(x,y)>=1 else{throw Issue("第 \(i+1) 页宽高至少为 1 pt，请增大尺寸。")}
  guard max(x,y)<=16000.000001 else{
   throw Issue("第 \(i+1) 页为 \(u.dimensions(x,y))，超出当前上限 16,000 pt（约 564.44 cm）。请调小尺寸。")
  }
  return CanvasPage(width:x,height:y,scale:s,unit:u,printPlan:nil)
 }
 func resolve(_ boards:[Obj])throws->[CanvasPage]{
  let pages=try boards.enumerated().map{try page($0.element,at:$0.offset)}
  // The bridge uses a regular grid with a 48 pt gutter. Reject an oversized
  // batch before opening a new Illustrator document.
  if pages.count>1{
   let maxW=pages.map(\.outerWidth).max()!,maxH=pages.map(\.outerHeight).max()!
   let cols=Int(floor((16048.000001)/(maxW+48))),rows=Int(floor((16048.000001)/(maxH+48)))
   guard cols*rows>=pages.count else{throw Issue("合并后的画板超过 16,000 pt 画布。请调小尺寸或分批导出。")}
  }
  return pages
 }
 func summary(_ boards:[Obj])->String{
  guard !boards.isEmpty else{return "成品尺寸        待载入设计稿"}
  let details=boards.enumerated().map{(i,b) in
   let size=(try? page(b,at:i).caption) ?? "尺寸待确认"
   return boards.count==1 ? (bleed ? "成品尺寸        ":"画板尺寸        ")+size:"\(i+1). \(b["name"] as? String ?? "画板")   \(size)"
  }
  return (boards.count>1 ? "画板数量        \(boards.count) 个\n":"")+details.joined(separator:"\n")+"\n印刷出血        "+(bleed ? "上下左右各 3 mm，原稿已含出血":"未设置")
 }
}
