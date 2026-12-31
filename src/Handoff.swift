import AppKit
import Foundation

// Figma chooses the save path. Accept only new, complete files with a supported
// delivery ticket. Deep links can never specify a path, command or destination.
final class Handoff {
 private let started=Date()
 private var expected:String?
 private var expires=Date.distantPast
 private var seen=Set<String>()
 private var checked=[URL:Date]()
 private var pending=[URL:Int]()
 private var rejected=[URL:Int]()
 var unreadable=false
 var locations:[URL]{
  let fm=FileManager.default
  var dirs=[FileManager.SearchPathDirectory.downloadsDirectory,.desktopDirectory].compactMap{fm.urls(for:$0,in:.userDomainMask).first}
  if let extra=UserDefaults.standard.url(forKey:"receiveFolder"),extra.isFileURL,!dirs.contains(extra){dirs.append(extra)}
  return dirs
 }
 func wake(_ url:URL){
  guard url.scheme=="layerport",url.host=="receive" || url.host=="image",url.path.range(of:"^/lp7-[0-9a-f]{32}$",options:.regularExpression) != nil else{return}
  let id=url.lastPathComponent
  if seen.contains(id){return}
  expected=id;expires=Date().addingTimeInterval(300);checked.removeAll()
 }
 func mark(_ d:Obj){
  if let id=d["handoff"] as? String{seen.insert(id);if expected==id{expected=nil}}
 }
 func next(_ dirs:[URL]?=nil)->(URL,Obj)?{
  let fm=FileManager.default,now=Date()
  if expires<now{expected=nil}
  let roots=dirs ?? locations
  for root in roots {
   let dir=URL(fileURLWithPath:root.path,isDirectory:true)
   guard let date=try? dir.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate,checked[dir] != date else{continue}
   guard let urls=try? fm.contentsOfDirectory(at:dir,includingPropertiesForKeys:nil,options:[.skipsHiddenFiles])else{unreadable=true;continue}
   checked[dir]=date
   for u in urls where u.pathExtension.lowercased()=="layerport"{
    guard let meta=try? u.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.contentModificationDateKey]),
          meta.isRegularFile==true,meta.isSymbolicLink==false,let modified=meta.contentModificationDate,
          modified>=started.addingTimeInterval(expected==nil ? -1 : -300),abs(modified.timeIntervalSince(now))<600 else{continue}
    if pending[u]==nil{pending[u]=0}
   }
  }
  for path in Array(pending.keys){
   let u=URL(fileURLWithPath:path.path)
   guard roots.contains(where:{$0.standardizedFileURL.path==u.deletingLastPathComponent().standardizedFileURL.path}),let meta=try? u.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey]),let size=meta.fileSize,
         size<600_000_000,meta.isRegularFile==true,meta.isSymbolicLink==false else{pending[u]=nil;continue}
   if pending[u] != size{pending[u]=size;continue}
   if size==0{continue}
   pending[u]=nil
   guard let f=try? FileHandle(forReadingFrom:u) else{continue}
   let prefix=(try? f.read(upToCount:90)) ?? Data()
   try? f.close()
   let header=String(decoding:prefix,as:UTF8.self)
   guard header.hasPrefix("{\"handoff\":\"lp7-"),header.count>=49 else{continue}
   let token=String(header.dropFirst(12).prefix(36))
   guard !seen.contains(token),token.range(of:"^lp7-[a-f0-9]{32}$",options:.regularExpression) != nil else{continue}
   guard let d=try? loadDoc(u) else{
    let tries=(rejected[u] ?? 0)+1;rejected[u]=tries;if tries<8{pending[u]=size};continue
   }
   let modified=(try? u.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate)?.timeIntervalSince(started) ?? -10
   guard d["handoff"] as? String==token,d["source"] as? String=="figma",
         let generator=d["generator"] as? String,["LayerPort 0.7","LayerPort 0.8","LayerPort 0.9.1","LayerPort 0.9.2"].contains(generator),let ms=d["created"] as? Double,
         abs(ms/1000-now.timeIntervalSince1970)<7200,
         token==expected || modified >= -1 else{continue}
   mark(d);return (u,d)
  }
  return nil
 }
}
