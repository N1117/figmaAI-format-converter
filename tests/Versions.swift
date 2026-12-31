import Foundation
import AppKit
@main struct Versions {
 static func main()throws {
  let dir=URL(fileURLWithPath:FileManager.default.currentDirectoryPath).child("build").child("Session-"+UUID().uuidString)
  let fm=FileManager.default
  try fm.createDirectory(at:dir,withIntermediateDirectories:true)
  defer{try? fm.removeItem(at:dir)}
  let demo=try loadDoc(URL(fileURLWithPath:"resources/Demo.layerport"))
  let image=try pngData(demo["ref"]), key="lp7-"+String(repeating:"c",count:32)
  let picture:Obj=["kind":"bitmap","imageIndex":0,"name":"source","x":-180,"y":-105,"w":1080,"h":630,"alpha":1,"asset":"/invalid"]
  let shape:Obj=["x":0,"y":0,"w":720,"h":420,"radius":0,"path":"M0 0 H720 L360 420 Z","matrix":[1,0,0,0,1,0]]
  let mask:Obj=["kind":"group","x":0,"y":0,"w":720,"h":420,"alpha":1,"clip":shape,"kids":[picture]]
  var d=demo;d["kids"]=[mask]
  var wrapped:Obj=["boards":[d,d],"version":2,"name":"multi","source":"figma","w":720,"h":420,"assets":[["w":720,"h":420,"data":demo["ref"]!]],"generator":"LayerPort 0.9.2","created":Date().timeIntervalSince1970*1000]
  let raw=try JSONSerialization.data(withJSONObject:wrapped,options:.withoutEscapingSlashes)
  let input=dir.child("test.layerport"),path=URL(fileURLWithPath:"resources/bridge.jsx")
  let first=Handoff()
  let bytes=Data(("{\"handoff\":\""+key+"\",").utf8)+raw.dropFirst()
  try bytes.prefix(100).write(to:input)
  precondition(first.next([dir])==nil && first.next([dir])==nil)
  try bytes.write(to:input,options:.atomic)
  let parsed=first.next([dir]) ?? first.next([dir])
  guard let parsed=parsed else{throw Issue("自动接收失败")}
  precondition(first.next([dir])==nil && parsed.1["name"] as? String=="multi")
  try fm.setAttributes([.modificationDate:Date().addingTimeInterval(-50)],ofItemAtPath:input.path)
  let cold=Handoff()
  precondition(cold.next([dir])==nil && cold.next([dir])==nil)
  cold.wake(URL(string:"layerport://image/"+key)!)
  precondition(cold.next([dir])==nil && cold.next([dir]) != nil)
  print("Handoff: stable file, retry, reactivation, old file exclusion, single delivery OK")
  let j=try prepare(parsed.1,dir:dir.child("output"),template:path)
  let actual=try Data(contentsOf:j.dir.child("original-0.png"))
  let result=try String(contentsOf:j.script,encoding:.ascii)
  precondition(actual==image && !result.contains("/invalid") && result.contains("\"parts\":") && !result.contains(demo["ref"] as! String))
  precondition(fm.fileExists(atPath:j.dir.child("source-1.png").path))
  wrapped["assets"]=[["w":721,"h":420,"data":demo["ref"]!]]
  do{_=try prepare(wrapped,dir:dir.child("bad"),template:path);fatalError("wrong image accepted")}catch is Issue{}
  print("Multi-board: embedded image bytes identical, original dimensions, vector clip, invalid original rejected OK")
  let pin=try validatedSVG(##"<svg><path id="Here / &#229;&#189;&#147;" d="M0 0L1 1Z" fill="#FF0000"/></svg>"##)
  precondition(!pin.contains("&#") && vectorSpec(pin)?["fill"] as? [Int]==[255,0,0])
  for unsafe in ["<svg><image href=\"https://example.org/a\"/></svg>","<svg><path fill=\"&#117;rl(a)\"/></svg>","<svg><path id=\"&#65;\"/><script/></svg>"]{
   do{_=try validatedSVG(unsafe);fatalError("unsafe SVG accepted")}catch is Issue{}
  }
  var flat:Obj=["version":2,"source":"figma","w":180.0,"h":105.0,"imageScale":4,
   "kids":[picture],"ref":demo["ref"]!,"assets":[["w":720,"h":420,"data":demo["ref"]!]]]
  let cleaned=try imageDocument(flat)
  let full=(cleaned["kids"] as! [Obj])[0]
  precondition(full["x"] as? Double==0 && full["w"] as? Double==180 && full["asset"]==nil)
  let placed=try prepare(cleaned,dir:dir.child("flat"),template:path)
  let original=try Data(contentsOf:placed.dir.child("original-0.png"))
  precondition(original==image)
  flat["kids"]=[mask]
  do{_=try imageDocument(flat);fatalError("non-image accepted")}catch is Issue{}
  print("SVG metadata, external resources, 4x native bitmap placement and image-only validation OK")
  var text:Obj=["value":"Hi you\nnew","rows":[["value":"Hi ","start":0,"x":3,"y":11],["value":"you","start":3,"x":6,"y":24],["value":"new","start":7,"x":1,"y":46]],"runs":[["start":0,"end":4,"style":"Bold","leading":13],["start":4,"end":10,"style":"Regular","leading":13]],"samples":["4":[1,2,3]]]
  text=try JSONSerialization.jsonObject(with:JSONSerialization.data(withJSONObject:text)) as! Obj
  try composeStory(&text)
  let runs=text["runs"] as! [Obj]
  precondition(text["value"] as? String=="Hi\ryou\rnew" && runs.count==3 && runs[2]["leading"] as? Double==22 && runs[1]["start"] as? Int==4)
  print("Story: mixed style, centered lines, blank paragraph spacing, Unicode offsets OK")
 }
}
