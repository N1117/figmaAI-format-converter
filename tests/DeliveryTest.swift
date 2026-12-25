import Foundation
@main struct TestDelivery{
 static func main()throws{
  let fm=FileManager.default
  let suite="LayerPort.Test.\(UUID().uuidString)"
  let prefs=UserDefaults(suiteName:suite)!
  defer{prefs.removePersistentDomain(forName:suite)}
  var book=BriefLibrary.read(prefs)
  precondition(book.last.blank)
  book.title="折页";book.last.paper="测试纸 A";book.last.method="打样";book.last.notes="测试备注\n需要复核";book.save()
  book.title="桌牌";book.last.paper="测试纸 B";book.save();book.last.qty="30 张";book.persist(prefs)
  var read=BriefLibrary.read(prefs)
  precondition(read==book && read.presets.count==2)
  read.select("折页")
  precondition(read.last.paper=="测试纸 A" && read.last.qty.isEmpty)
  let page=read.last.render(name:"图稿",size:"A4 210 × 297 mm",outline:true)
  precondition(page.contains("待确认") && page.contains("已转曲") && page.contains("测试备注\n需要复核"))
  let base=try Delivery.workingDirectory()
  try fm.createDirectory(at:base,withIntermediateDirectories:false)
  defer {Delivery.cleanup(base)}
  let out=base.child("Final")
  try fm.createDirectory(at:out,withIntermediateDirectories:false)
  let name="../\\AC / 测试：\n file"
  let url=Delivery.destination(at:out,name:name,printPlan:nil,outline:true,incoming:true)
  precondition(url.deletingLastPathComponent().path==out.path && url.lastPathComponent.hasSuffix("-转曲.ai"))
  let sample=URL(fileURLWithPath:"resources/Bleed3.ai")
  try fm.copyItem(at:sample,to:url)
  let next=Delivery.destination(at:out,name:name,printPlan:nil,outline:true,incoming:true)
  precondition(next != url)
  let faces=["test":UsedFace(family:"Missing Font",style:"Regular",name:"FontNotInstalled")]
  try JSONEncoder().encode(faces).write(to:base.child("fonts.json"))
  let archive=try Delivery.bundle(ai:url,jobDir:base,spec:page,fonts:true,license:URL(fileURLWithPath:"resources/OFL.txt"))
  precondition(archive.included==0 && archive.skipped.count==1 && fm.fileExists(atPath:archive.file.path))
  let zip=try Data(contentsOf:archive.file)
  let utf8Header=Data([0x50,0x4b,0x03,0x04])
  precondition(zip.starts(with:utf8Header) && zip.range(of:Data("制作说明.txt".utf8)) != nil)
  var checked=0
  for idx in 0..<zip.count-50 where zip[idx]==0x50 && zip[idx+1]==0x4b && zip[idx+2]==1 && zip[idx+3]==2{
   let size=Int(zip[idx+28])+256*Int(zip[idx+29])
   if idx+46+size<=zip.count,let entry=String(data:zip[(idx+46)..<(idx+46+size)],encoding:.utf8),entry.contains("制作说明"){
    precondition(zip[idx+9] & 8 != 0);checked+=1
   }
  }
  precondition(checked==1)
  let all=try fm.contentsOfDirectory(atPath:out.path)
  precondition(all.count==2&&all.allSatisfy{$0.hasSuffix(".ai")||$0.hasSuffix(".zip")})
  let unique=URL(fileURLWithPath:"build/Delivery-"+String(UUID().uuidString.prefix(6)))
  var input=try loadDoc(URL(fileURLWithPath:"resources/Demo.layerport"))
  input["saveURL"]="invalid-external";input["outline"]=true
  let j=try prepare(input,dir:unique,template:URL(fileURLWithPath:"resources/bridge.jsx"),outline:false,destination:next)
  let script=try String(contentsOf:j.script,encoding:.ascii)
  precondition(!script.contains("invalid-external") && script.contains("\"outline\":false") && j.result==next)
  print("Local drafts, two named presets, independent files, safe naming, no overwrite, archive contents and unsupported fonts OK")
 }
}
