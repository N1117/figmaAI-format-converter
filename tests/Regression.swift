import Foundation
@main struct Regression {
 static func main()throws{
  let simple=vectorSpec(##"<svg width="11" height="2" fill="none"><path d="M10.82 .72H0" stroke-width="1.44" stroke="#535456"/></svg>"##)
  precondition(simple?["stroke"] as? [Int] == [83,84,86])
  let data=vectorSpec(#"<svg><path d="M0 0h4v4h-4Z M1 1 Q0 1 2 2T3 3Z" fill-rule="evenodd" fill="black"/></svg>"#)
  precondition((data?["parts"] as? [Obj])?.count == 2)
  let fit=vectorSpec(#"<svg><path d="M4 1H14V6H4Z M6 2H8V4Z" fill="black"/></svg>"#,fit:CGSize(width:20,height:10))!
  let flat=fit["parts"] as! [Obj],inner=flat[1]["knots"] as! [[Double]]
  precondition(fit["fitted"] as? Bool==true && inner[0][0]==4 && inner[0][1]==2 && inner[1][0]==8)
  precondition(vectorSpec(#"<svg><path d="M1 2A2 1 0 0 0 2 1Z" /></svg>"#)==nil)
  let src=URL(fileURLWithPath:"resources/Demo.layerport")
  var input=try loadDoc(src)
  precondition(PrintPlan(input)?.standard==nil)
  var a4=input
  a4["w"]=2160.0;a4["h"]=3030.0
  let plan=PrintPlan(a4)!
  try plan.verify(URL(fileURLWithPath:"resources/Bleed3.ai"))
  let fixture=try prepare(a4,dir:URL(fileURLWithPath:"build/A4-"+String(UUID().uuidString.prefix(6))),template:URL(fileURLWithPath:"resources/bridge.jsx"))
  let printJS=try String(contentsOf:fixture.script,encoding:.ascii)
  precondition(printJS.contains("\"printPlan\":") && FileManager.default.fileExists(atPath:fixture.dir.child("Assets/Bleed3.ai").path))
  let off=try prepare(a4,dir:URL(fileURLWithPath:"build/Unscaled-"+String(UUID().uuidString.prefix(6))),template:URL(fileURLWithPath:"resources/bridge.jsx"),printMode:false)
  let pxJS=try String(contentsOf:off.script,encoding:.ascii)
  precondition(!pxJS.contains("\"printPlan\":") && !FileManager.default.fileExists(atPath:off.dir.child("Assets/Bleed3.ai").path))
  precondition(plan.description=="A4 · 210 × 297 mm")
  let pt=PrintPlan.pointsPerMM,bleed=plan.settings["bleed"] as! Double,scale=plan.settings["scale"] as! Double
  precondition(abs(bleed-3*pt)<0.000001 && abs(2160*scale-2*bleed-210*pt)<0.000001 && abs(3030*scale-2*bleed-297*pt)<0.000001)
  a4["w"]=3030.0;a4["h"]=2160.0
  precondition(PrintPlan(a4)?.description=="A4 · 297 × 210 mm")
  a4["w"]=2100.0;a4["h"]=2970.0
  precondition(PrintPlan(a4)?.standard==nil)
  a4["w"]=60.0
  precondition(PrintPlan(a4)==nil)
  print("A4, landscape, 30 px each side, unbled and small-frame checks passed.")
  input["kids"]=[["name":"中文字—测试","kind":"svg","xml":"<svg><path d=\"M0 0H10V20Z\" fill=\"black\"/></svg>","x":0,"y":0,"w":10,"h":20,"alpha":1]]
  let task=try prepare(input,dir:URL(fileURLWithPath:"build/Regression-"+String(UUID().uuidString.prefix(6))),template:URL(fileURLWithPath:"resources/bridge.jsx"))
  let js=try String(contentsOf:task.script,encoding:.ascii)
  precondition(js.contains("\\u2014") && js.contains("\\u4e2d") && js.contains("\"native\":") && !js.contains("items[i].duplicate(p"))
  print("Paths, complex fallback, ExtendScript Unicode and native rendering checks passed.")
 }
}
