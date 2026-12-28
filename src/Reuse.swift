import Foundation
import CryptoKit

// Only lives for the currently loaded source. Do not reuse changed artwork
// or carry a user's edits to a later export without their knowledge.
struct ReusableAI {
 let original:URL,stamp:SHA256.Digest,fonts:Data,log:String
 let canvas:CanvasOptions,outline:Bool
 init?(_ job:Job,canvas:CanvasOptions,outline:Bool,report:String){
  guard job.incoming,report.hasPrefix("OK"),!report.contains("字体替换"),
        let list=try? Data(contentsOf:job.dir.child("fonts.json")),
        let digest=Self.digest(job.result) else{return nil}
  self.original=job.result;self.stamp=digest;self.fonts=list;self.canvas=canvas;self.outline=outline
  log=report.components(separatedBy:.newlines).filter{!$0.hasPrefix("耗时") && !$0.hasPrefix("Illustrator 用时")}.joined(separator:"\n")
 }
 private static func digest(_ url:URL)->SHA256.Digest? {
  guard let a=try? url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey]),a.isRegularFile==true,a.isSymbolicLink==false,
        let bytes=try? Data(contentsOf:url,options:.mappedIfSafe) else{return nil}
  return SHA256.hash(data:bytes)
 }
 func duplicate(into target:URL,folder:URL,canvas:CanvasOptions,outline:Bool)throws->Job?{
  let fm=FileManager.default
  guard self.canvas==canvas,self.outline==outline,target.pathExtension=="ai",!fm.fileExists(atPath:target.path),
        Self.digest(original)==stamp else{return nil}
  let j=Job(dir:folder,incoming:true,destination:target)
  try fm.createDirectory(at:folder,withIntermediateDirectories:false)
  let staged=folder.child("Verified.ai")
  do{
   try fm.copyItem(at:original,to:staged)
   guard Self.digest(staged)==stamp else{Delivery.cleanup(folder);return nil}
   try fonts.write(to:folder.child("fonts.json"))
   try (log+"\n同一稿件与画板尺寸、出血、转曲设置 · 已核验并复用上次生成的 AI").write(to:j.report,atomically:true,encoding:.utf8)
   try fm.moveItem(at:staged,to:target)
   return j
  }catch{Delivery.cleanup(folder);throw error}
 }
}
