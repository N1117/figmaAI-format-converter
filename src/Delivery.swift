import AppKit
import CoreText
import Foundation

struct PrintBrief:Codable,Equatable {
 var paper="",weight="",method="",sides="",finish="",qty="",notes=""
 var blank:Bool{[paper,weight,method,sides,finish,qty,notes].allSatisfy{$0.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty}}
 func render(name:String,size:String,outline:Bool,imageOnly:Bool=false)->String{
  func value(_ s:String)->String{
   let t=s.trimmingCharacters(in:.whitespacesAndNewlines)
   return t.isEmpty ? "待确认":t
  }
  return [
   name+"  |  制作说明", "",size,
   "纸张 / 材料    "+value(paper),"克重 / 厚度    "+value(weight),
   "印刷方式        "+value(method),"印刷面数        "+value(sides),
   "后道工艺        "+value(finish),"制作数量        "+value(qty),
   "", "文件    Illustrator · RGB · 已嵌入图片 · "+(imageOnly ? "高清整图":outline ? "文字已转曲":"保留可编辑文字"),
   "备注    "+value(notes),"",
   "请按成品尺寸核对文件，有待确认项请先反馈，确认后再制作。"
  ].joined(separator:"\n")
 }
}
struct BriefLibrary:Codable,Equatable {
 var last=PrintBrief()
 var title=""
 var presets=[String:PrintBrief]()
 static let key="studio.ning.layerport.print-brief.v1"
 static func read(_ defaults:UserDefaults = .standard)->Self {
  guard let data=defaults.data(forKey:key),let list=try? JSONDecoder().decode(Self.self,from:data) else{return Self()}
  return list
 }
 func persist(_ defaults:UserDefaults = .standard){
  if let data=try? JSONEncoder().encode(self){defaults.set(data,forKey:Self.key)}
 }
 mutating func save(){
  let id=title.trimmingCharacters(in:.whitespacesAndNewlines)
  if !id.isEmpty{presets[id]=last;title=id}
 }
 mutating func select(_ key:String){if let preset=presets[key]{last=preset;title=key}}
}
struct UsedFace:Codable {
 let family:String,style:String,name:String
 var caption:String{family+" "+style}
 private func normalized(_ string:String)->String{string.lowercased().filter{$0.isLetter || $0.isNumber}}
 // Resolve only fonts enumerated by CoreText. Exchange files cannot name a path to copy.
 func distributable()->(URL,String)?{
  var font=CTFontCreateWithName(name as CFString,16,nil)
  if normalized(CTFontCopyFamilyName(font) as String) != normalized(family){
   let folder=FileManager.default.homeDirectoryForCurrentUser.child("Library/Fonts")
   let matching=(try? FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil)) ?? []
   for u in matching where !family.isEmpty && ["otf","ttf"].contains(u.pathExtension.lowercased()) && normalized(u.lastPathComponent).hasPrefix(normalized(family)){
    _=CTFontManagerRegisterFontsForURL(u as CFURL,.process,nil)
   }
   font=CTFontCreateWithName(name as CFString,16,nil)
  }
  guard normalized(CTFontCopyFamilyName(font) as String)==normalized(family),
        let path=CTFontCopyAttribute(font,kCTFontURLAttribute) as? URL,
        let license=CTFontCopyName(font,kCTFontLicenseNameKey) as String?,
        license.lowercased().contains("sil open font license"), license.contains("1.1"),
        let cp=CTFontCopyName(font,kCTFontCopyrightNameKey) as String?,!cp.isEmpty else{return nil}
  let file=path.resolvingSymlinksInPath()
  guard ["ttf","otf"].contains(file.pathExtension.lowercased()),!file.path.hasPrefix("/System/"),
        FileManager.default.isReadableFile(atPath:file.path),
        (try? file.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile)==true else{return nil}
  let post=normalized(CTFontCopyPostScriptName(font) as String)
  let isVariable=(CTFontCopyVariationAxes(font) as? [Any] ?? []).count>0
  guard post==normalized(name)||isVariable else{return nil}
  return (file,cp)
 }
}
struct SendPack {
 let file:URL
 let included:Int
 let skipped:[String]
}
enum Delivery {
 static let fm=FileManager.default
 static func destination(at dir:URL,name:String,printPlan:PrintPlan?,outline:Bool,incoming:Bool,imageOnly:Bool=false)->URL{
  let keep=CharacterSet(charactersIn:"/\\:*?\"<>|").union(.controlCharacters)
  var stem=name.components(separatedBy:keep).joined(separator:"-").trimmingCharacters(in:CharacterSet(charactersIn:" .\t\n"))
  while stem.utf8.count>120{stem.removeLast()}
  if stem.isEmpty{stem="LayerPort"}
  if !incoming{stem="Figma"}
  else{
   if let p=printPlan{stem+="-"+(p.standard ?? "印刷")+"-3mm"}
   stem+=imageOnly ? "-高清整图":outline ? "-转曲":"-可编辑"
  }
  var index=1
  while true {
   let id=stem+(index>1 ? "-\(index)":"")
   let file=dir.child(id+(incoming ? ".ai":".layerport"))
   if !fm.fileExists(atPath:file.path) && !fm.fileExists(atPath:dir.child(id+"-供应商.zip").path){return file}
   index+=1
  }
 }
 static func workingDirectory()throws->URL{
  let root=fm.temporaryDirectory.child("LayerPort-Jobs")
  try fm.createDirectory(at:root,withIntermediateDirectories:true)
  return root.child(UUID().uuidString)
 }
 static func cleanup(_ folder:URL){
  let root=fm.temporaryDirectory.child("LayerPort-Jobs").standardizedFileURL
  guard folder.deletingLastPathComponent().standardizedFileURL.path==root.path,UUID(uuidString:folder.lastPathComponent) != nil else{return}
  try? fm.removeItem(at:folder)
 }
 // macOS zip writes UTF-8 entry names without the language flag. Mark both headers
 // in our new archive so a Windows supplier sees the same names as in Finder.
 static func setUTF8Names(_ url:URL)throws{
  let f=try FileHandle(forUpdating:url);defer{try? f.close()}
  let length=try f.seekToEnd()
  let bad=Issue("无法确认 ZIP 中的中文文件名。请换用较小的交付文件。")
  guard length>=22,length<0xffffffff else{throw bad}
  func read(_ pos:Int,_ count:Int)throws->Data{
   guard pos>=0,pos+count<=Int(length) else{throw bad}
   try f.seek(toOffset:UInt64(pos))
   guard let data=try f.read(upToCount:count),data.count==count else{throw bad}
   return data
  }
  func u16(_ bytes:Data,_ offset:Int)->Int{Int(bytes[offset])+256*Int(bytes[offset+1])}
  func u32(_ bytes:Data,_ offset:Int)->Int{u16(bytes,offset)+65536*u16(bytes,offset+2)}
  func mark(_ pos:Int,_ byte:UInt8)throws{
   try f.seek(toOffset:UInt64(pos));try f.write(contentsOf:Data([byte|8]))
  }
  let end=try read(Int(length)-22,22)
  guard u32(end,0)==0x06054b50,u16(end,20)==0,u16(end,10)<65535 else{throw bad}
  var offset=u32(end,16)
  for _ in 0..<u16(end,10){
   let h=try read(offset,46)
   guard u32(h,0)==0x02014b50 else{throw bad}
   let local=u32(h,42),n=u16(h,28)
   let l=try read(local,30),raw=try read(offset+46,n)
   guard u32(l,0)==0x04034b50,u16(l,26)==n,try read(local+30,n)==raw,
         String(data:raw,encoding:.utf8) != nil else{throw bad}
   if raw.contains(where:{$0>127}){try mark(offset+9,h[9]);try mark(local+7,l[7])}
   offset+=46+n+u16(h,30)+u16(h,32)
  }
  guard offset==Int(length)-22 else{throw bad}
 }
 static func bundle(ai:URL,jobDir:URL,spec:String?,fonts:Bool,license:URL)throws->SendPack{
  let folder=jobDir.child("Pack-"+String(UUID().uuidString.prefix(8)))
  try fm.createDirectory(at:folder,withIntermediateDirectories:false)
  defer{try? fm.removeItem(at:folder)}
  let name=ai.deletingPathExtension().lastPathComponent
  let output=ai.deletingLastPathComponent().child(name+"-供应商.zip")
  guard !fm.fileExists(atPath:output.path) else{throw Issue("已存在同名交付包，本次未覆盖。")}
  try fm.copyItem(at:ai,to:folder.child(ai.lastPathComponent))
  if let spec=spec{try (spec+"\n").write(to:folder.child("制作说明.txt"),atomically:true,encoding:.utf8)}
  var included=Set<URL>(),missing=[String]()
  if fonts{
   let raw=try Data(contentsOf:jobDir.child("fonts.json"))
   let faces=try JSONDecoder().decode([String:UsedFace].self,from:raw)
   let dir=folder.child("Fonts")
   try fm.createDirectory(at:dir,withIntermediateDirectories:false)
   var records=[String](),rights=Set<String>()
   for face in faces.values.sorted(by:{$0.name<$1.name}){
    if let (file,cp)=face.distributable(){
     let dst=dir.child(file.lastPathComponent)
     if !included.contains(file){
      if fm.fileExists(atPath:dst.path){missing.append(face.caption);continue}
      try fm.copyItem(at:file,to:dst);included.insert(file);rights.insert(cp)
     }
     records.append(face.caption+"    "+file.lastPathComponent)
    }else{missing.append(face.caption)}
   }
   if !included.isEmpty{
    let text=try String(contentsOf:license,encoding:.utf8)
    guard text.contains("SIL OPEN FONT LICENSE"),text.contains("DISCLAIMER") else{throw Issue("缺少字体许可说明。")}
    try (rights.sorted().joined(separator:"\n")+"\n\n"+text).write(to:dir.child("OFL.txt"),atomically:true,encoding:.utf8)
   }
   if !missing.isEmpty{records+=["","未附带字体文件，请核对安装和授权"]+missing}
   if faces.isEmpty{records=["没有需要打包的原生文字字体。"]}
   try (records.joined(separator:"\n")+"\n").write(to:dir.child("字体清单.txt"),atomically:true,encoding:.utf8)
  }
  let tmp=jobDir.child(UUID().uuidString+".zip")
  defer{try? fm.removeItem(at:tmp)}
  let zip=Process();zip.executableURL=URL(fileURLWithPath:"/usr/bin/zip");zip.currentDirectoryURL=folder
  zip.arguments=["-q","-r","-X",tmp.path,"."]
  try zip.run();zip.waitUntilExit()
  guard zip.terminationStatus==0 else{throw Issue("交付包未能创建，AI 已单独保存。")}
  try setUTF8Names(tmp)
  try fm.copyItem(at:tmp,to:output)
  return SendPack(file:output,included:included.count,skipped:missing)
 }
}

