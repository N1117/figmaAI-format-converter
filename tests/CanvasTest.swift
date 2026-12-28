import Foundation
import CoreGraphics

@main struct CanvasTest {
 static func close(_ value:Double,_ expected:Double){
  precondition(abs(value-expected)<0.00001,"\(value) differs from \(expected)")
 }
 static func main() throws{
  let source=try loadDoc(URL(fileURLWithPath:"resources/Demo.layerport"))
  func board(_ width:Double,_ height:Double)->Obj{
   var b=source;b["w"]=width;b["h"]=height;return b
  }
  let pages=[board(800,2000),board(400,1000),board(600,400)]
  var options=CanvasOptions()
  options.set(.width(points:80*CanvasUnit.cm.points,unit:.cm),at:0,in:pages,batch:true)
  let out=try options.resolve(pages)
  precondition(out.map(\.caption)==["80 × 200 cm","80 × 200 cm","600 × 400 px"])
  close(out[0].scale,72/25.4);close(out[1].scale,2*out[0].scale);close(out[2].scale,1)
  let sizing=options.summary(pages)
  precondition(sizing.components(separatedBy:"80 × 200 cm").count==3 && sizing.contains("600 × 400 px"))
  var physical=CanvasOptions()
  physical.set(.mapping(.cm),at:0,in:pages,batch:true)
  do{_=try physical.resolve(pages);fatalError("Oversized page")}catch is Issue{}
  let cm=try physical.page(board(80,200),at:0)
  close(cm.width,out[0].width);close(cm.height,out[0].height)
  physical.set(.mapping(.mm),at:0,in:pages,batch:false)
  close(try physical.page(pages[0],at:0).scale,72/25.4)
  physical.set(.mapping(.tenthMM),at:0,in:pages,batch:true)
  close(try physical.page(pages[0],at:0).scale,72/254)
  physical.set(.original,at:0,in:pages,batch:true)
  precondition(physical==CanvasOptions())
  do{_=try physical.resolve([board(12000,12000),board(12000,12000)]);fatalError("Oversized grid")}catch is Issue{}
  for width in [0.0,-1.0,.nan,.infinity]{
   physical.set(.width(points:width,unit:.mm),at:0,in:pages,batch:false)
   do{_=try physical.resolve(pages);fatalError("invalid size")}catch is Issue{}
  }
  let bleed=try CanvasOptions(bleed:true).page(board(2160,3030),at:0)
  precondition(bleed.caption=="A4 · 210 × 297 mm")
  try bleed.verify(CGPDFDocument(URL(fileURLWithPath:"resources/Bleed3.ai") as CFURL)!,at:1)
  print("Canvas: linked dimensions, independent multi-board scales, mm/cm/px, 3 mm bleed, supplier size and overflow OK")
  for (alignment,dx) in [("INSIDE",0.34),("CENTER",0.0),("OUTSIDE",-0.34)]{
   let shape:Obj=["kind":"rect","name":"pin","stroke":[255,255,255,0.55],"weight":0.68,"x":430.63,"y":404.04,"w":13.06,"h":13.06,"radius":725.0,"align":alignment]
   let path=try strokeGeometry(shape)!
   close(path["x"] as! Double,430.63+dx);close(path["y"] as! Double,404.04+dx)
   close(path["w"] as! Double,13.06-2*dx);close(path["radius"] as! Double,6.53-dx)
  }
  print("Stroke: centerline matches inside/center/outside, subpixel weights and clamped circle radius OK")
  for alphas in [[0.65,0.96,0.65],[0.96,0.65,0.65],[0,0.96,0.65]]{
   let runs:[Obj]=alphas.enumerated().map{(i,a)->Obj in ["start":i,"end":i+1,"fill":[255.0,255.0,255.0,a],"style":a>0.9 ? "Bold":"Medium"]}
   var node:Obj=["runs":runs,"value":"ABC","samples":["1":[60,90,120]]]
   precondition(hasMixedAlpha(node))
   let bg=[5.0,6.0,7.0]
   try matchTextOpacity(&node,backdrop:bg)
   for (i,r) in (node["runs"] as! [Obj]).enumerated(){
    let color=r["fill"] as! [Double]
    close(color[3],0.96)
    for c in 0..<3{close(color[c]*color[3]+bg[c]*(1-color[3]),255*alphas[i]+bg[c]*(1-alphas[i]))}
   }
   precondition(!hasMixedAlpha(node))
  }
  print("Text: high contrast first, middle, transparent first and multi-run compositing OK")
  let root=URL(fileURLWithPath:"build/Canvas-"+UUID().uuidString)
  let fm=FileManager.default
  try fm.createDirectory(at:root,withIntermediateDirectories:false)
  defer{try? fm.removeItem(at:root)}
  let d:Obj=["name":"Test","source":"figma","version":2,"boards":pages,"w":800,"h":2000,"outputScale":-900]
  let task=try prepare(d,dir:root.child("Out"),template:URL(fileURLWithPath:"resources/bridge.jsx"),canvas:options)
  let data=try String(contentsOf:task.script,encoding:.ascii).components(separatedBy:"var setup=")[1].components(separatedBy:";\n")[0]
  let all=try JSONSerialization.jsonObject(with:Data(data.utf8)) as! Obj
  for (i,b) in (all["boards"] as! [Obj]).enumerated(){close(b["outputScale"] as! Double,out[i].scale)}
  close(all["outputScale"] as! Double,out[0].scale)
  try Data("{}".utf8).write(to:task.dir.child("fonts.json"))
  try Data("test".utf8).write(to:task.result)
  let cached=ReusableAI(task,canvas:options,outline:false,report:"OK")!
  let stale=try cached.duplicate(into:root.child("Stale.ai"),folder:root.child("Stale"),canvas:CanvasOptions(),outline:false)
  precondition(stale==nil)
  let valid=try cached.duplicate(into:root.child("Copy.ai"),folder:root.child("Copy"),canvas:options,outline:false)
  precondition(valid != nil)
  print("Scale configuration: per-page handoff and cache invalidation OK")
 }
}
