import Foundation
import AppKit
typealias Obj = [String:Any]
struct Issue:LocalizedError{
 let message:String
 init(_ message:String){ self.message=message }
 var errorDescription:String?{message}
}
extension URL {
 func child(_ s:String)->URL{ appendingPathComponent(s) }
}
struct Job{
 let dir:URL
 let incoming:Bool
 var destination:URL?=nil
 var script:URL{dir.child("LayerPort.jsx")}
 var result:URL{destination ?? dir.child(incoming ? "Illustrator.ai":"Figma.layerport")}
 var report:URL{dir.child("report.txt")}
 var command:String{ self.appleScript(script) }
 func appleScript(_ script:URL)->String{
  let arg = (try! JSONSerialization.data(withJSONObject:[script.absoluteString],options:[.withoutEscapingSlashes]))
  let line="$.evalFile(new File("+String(decoding:arg,as:UTF8.self)+"[0]))"
  return """
  with timeout of 1200 seconds
    tell application id "com.adobe.illustrator"
      activate
      «event miscDjxM» "\(line.replacingOccurrences(of:"\\",with:"\\\\").replacingOccurrences(of:"\"",with:"\\\""))"
    end tell
  end timeout
  """
 }
}
func pngData(_ any:Any?) throws ->Data{
 guard let s=any as? String,let d=Data(base64Encoded:s),d.starts(with:[137,80,78,71,13,10,26,10]),d.count>24 else{throw Issue("PNG 数据不完整，请重新导出。")}
 return d
}
func loadDoc(_ url:URL)throws ->Obj{
 let data=try Data(contentsOf:url,options:.mappedIfSafe)
 guard data.count<600_000_000,let o=try JSONSerialization.jsonObject(with:data) as? Obj,
       let version=o["version"] as? Int,[1,2].contains(version),let src=o["source"] as? String,
       ["figma","illustrator"].contains(src),(o["boards"]==nil || (version==2 && src=="figma" && o["boards"] is [Obj])) else{throw Issue("请打开有效的 LayerPort 文件。")}
 try validateBoards(o)
 return o
}
func pages(_ o:Obj)->[Obj]{(o["boards"] as? [Obj]) ?? [o]}
func validateBoards(_ o:Obj)throws{
 let list=pages(o)
 guard (1...30).contains(list.count),list.allSatisfy({b in
  guard let w=b["w"] as? Double,let h=b["h"] as? Double,w>0,h>0,max(w,h)<=16000,
        b["source"] as? String==o["source"] as? String,let children=b["kids"] as? [Obj],!children.isEmpty,b["boards"]==nil else{return false}
  return true
 }) else{throw Issue("请检查画板数量、大小或内容。")}
}
func validateSVG(_ xml:String)throws{
 let bad="(?i)<!DOCTYPE|<!ENTITY|<\\?|<(?:[a-z0-9_]+:)?(?:script|image|foreignObject|iframe|embed|object|style|a|animate|set)\\b|\\son[a-z]+\\s*=|href\\s*=\\s*[\"'](?!#)|url\\(\\s*(?!#)|xml:base|@import|&#|\\\\"
 guard xml.contains("<svg"),xml.range(of:bad,options:.regularExpression)==nil else{throw Issue("包含未支持的外部资源或 SVG 内容，请在 Figma 中简化复杂矢量后重试。")}
}
// The original frame already contains bleed. Its outer edge is not the artboard.
struct PrintPlan {
 let widthMM:Double, heightMM:Double
 static let pxPerMM=10.0, bleedMM=3.0, pointsPerMM=72.0/25.4
 init?(_ input:Obj?){
  guard let d=input,d["source"] as? String=="figma",let w=d["w"] as? Double,let h=d["h"] as? Double,
        w.isFinite,h.isFinite,min(w,h)>=70,max(w,h)<=16000 else{return nil}
  widthMM=w/Self.pxPerMM-2*Self.bleedMM
  heightMM=h/Self.pxPerMM-2*Self.bleedMM
 }
 var standard:String?{
  for (i,pair) in [(841,1189),(594,841),(420,594),(297,420),(210,297),(148,210),(105,148)].enumerated(){
   if abs(min(widthMM,heightMM)-Double(pair.0)) < 0.002 && abs(max(widthMM,heightMM)-Double(pair.1)) < 0.002 {return "A\(i)"}
  }
  return nil
 }
 var description:String{
  let sizes=[widthMM,heightMM].map{String(format:"%.3f",$0).replacingOccurrences(of:"\\.?0+$",with:"",options:.regularExpression)}
  return (standard.map{$0+" · "} ?? "")+sizes.joined(separator:" × ")+" mm"
 }
 var settings:Obj{["scale":Self.pointsPerMM/Self.pxPerMM,"bleed":Self.bleedMM*Self.pointsPerMM,"width":widthMM*Self.pointsPerMM,"height":heightMM*Self.pointsPerMM]}
 func verify(_ url:URL,_ index:Int=1,_ count:Int=1)throws{
  guard let pdf=CGPDFDocument(url as CFURL),pdf.numberOfPages==count,let page=pdf.page(at:index) else{throw Issue("无法读取 AI 中的印刷页面。")}
  let t=page.getBoxRect(.trimBox),b=page.getBoxRect(.bleedBox),pt=Self.pointsPerMM
  let margins=[t.minX-b.minX,t.minY-b.minY,b.maxX-t.maxX,b.maxY-t.maxY]
  guard abs(t.width/pt-widthMM)<0.01,abs(t.height/pt-heightMM)<0.01,margins.allSatisfy({abs($0/pt-Self.bleedMM)<0.01}) else{throw Issue("印刷检查未通过。请核对 AI 文档的画板尺寸和四边出血。")}
 }
}
func prepare(_ input:Obj?,dir:URL,template:URL,printMode:Bool?=nil,outline:Bool=false,destination:URL?=nil,canvas:CanvasOptions?=nil,automated:Bool=false)throws->Job{
 let fm=FileManager.default
 var d=input ?? ["source":"illustrator"]
 // Only the Mac save panel can provide an external destination.
 d.removeValue(forKey:"saveURL")
 d["automated"]=automated
 d["outline"]=outline
 if let url=destination{
  guard url.isFileURL,!fm.fileExists(atPath:url.path),url.pathExtension==(input == nil ? "layerport":"ai") else{throw Issue("输出路径不可用或同名文件已存在。")}
  d["saveURL"]=url.absoluteString
 }
 d.removeValue(forKey:"printPlan")
 d.removeValue(forKey:"outputScale")
 let plan=PrintPlan(input)
 let automatic=printMode ?? (input.map{pages($0).allSatisfy{PrintPlan($0)?.standard != nil}} ?? false)
 let sizing=canvas ?? CanvasOptions(bleed:automatic)
 let output=try input.map{try sizing.resolve(pages($0))} ?? []
 if let first=output.first {d["outputScale"]=first.scale}
 if sizing.bleed {
  guard let plan=plan else{throw Issue("画框太小，扣除出血后画板不足 1 mm。")}
  d["printPlan"]=plan.settings
 }
 let j=Job(dir:dir,incoming:input != nil,destination:destination)
 try fm.createDirectory(at:dir,withIntermediateDirectories:false)
 var count=0,proof:ProofLayout?,proofBytes:Data?,proofWidth=0.0
 let assets=d.removeValue(forKey:"assets") as? [Obj] ?? []
 var assetKeys=[Int:String]()
 func materialize(_ index:Int)throws->String{
  if let k=assetKeys[index]{return k}
  guard assets.indices.contains(index),let encoded=assets[index]["data"] as? String,let data=Data(base64Encoded:encoded),
        data.starts(with:[137,80,78,71,13,10,26,10]) || data.starts(with:[255,216,255]),
        let src=CGImageSourceCreateWithData(data as CFData,nil),CGImageSourceGetCount(src)==1,
        let props=CGImageSourceCopyPropertiesAtIndex(src,0,nil) as? [CFString:Any],
        let w=props[kCGImagePropertyPixelWidth] as? Int,let h=props[kCGImagePropertyPixelHeight] as? Int,
        w==assets[index]["w"] as? Int,h==assets[index]["h"] as? Int,min(w,h)>0,max(w,h)<=32768,w*h<=260_000_000
   else{throw Issue("嵌入原图不完整或像素尺寸不符。")}
  let key="original-\(index)."+(data.first==137 ? "png":"jpg")
  try data.write(to:dir.child(key));assetKeys[index]=key;return key
 }
 var revised=[String]()
 func node(_ obj:Obj,depth:Int)throws->Obj{
  var a=obj
  count+=1
  guard count<10001,depth<96,let kind=a["kind"] as? String,["rect","ellipse","group","text","bitmap","svg"].contains(kind) else{ throw Issue("图层类型或数量超出当前支持范围。") }
  for k in ["x","y","w","h","alpha"]{guard let v=(a[k] as? NSNumber)?.doubleValue,abs(v)<=1000000 else{ throw Issue("图层位置无效。") }}
  for k in ["asset","fallbackAsset","native"]{a.removeValue(forKey:k)}
  a["strokeBox"]=try strokeGeometry(a)
  if let clip=a["clip"] as? Obj{
   a["clip"]=try clipGeometry(clip)
   for key in ["x","y","w","h","radius"] {
    guard let v=clip[key] as? Double,abs(v)<1000000,!(["w","h"].contains(key) && v<=0) else{throw Issue("无效的裁切边界。")}
   }
  }
  if kind=="text"{
   guard let value=a["value"] as? String,let runs=a["runs"] as? [Obj],!runs.isEmpty,
         runs.allSatisfy({r in (r["size"] as? Double ?? 0)>0 && (r["fill"] as? [Any] ?? []).count>=3}) else{throw Issue("缺少文字或字体信息。请重新导出。")}
   if let rows=a["rows"] as? [Obj],!rows.isEmpty{
    let actual=rows.compactMap{$0["value"] as? String}.joined()
    let norm:(String)->String={$0.filter{!$0.isWhitespace}}
    if norm(actual) != norm(value){a.removeValue(forKey:"rows");revised.append("忽略不完整的分行记录，按完整文字导入。")}
   }
  }
  if kind=="text",a["rows"]==nil,proof==nil,let bytes=proofBytes{proof=ProofLayout(bytes,proofWidth)}
  if kind=="text",a["rows"]==nil,let rows=proof?.recover(a){
   a["rows"]=rows
   revised.append(String((a["name"] as? String ?? "文字").prefix(35))+" · 根据原稿还原 \(rows.count) 行可编辑文字")
  }
  if kind=="text"{
   addGradientSamples(&a)
   if hasMixedAlpha(a){
    if proof==nil,let bytes=proofBytes{proof=ProofLayout(bytes,proofWidth)}
    let sampled=proof?.backdrop(a)
    try matchTextOpacity(&a,backdrop:sampled?.rgb ?? [128,128,128])
    revised.append(String((a["name"] as? String ?? "文字").prefix(24))+" · 分段明暗已匹配原稿底色，保留单个文本框"+(sampled?.stable==true ? "":"，背景不均匀或透明，请校样"))
   }
   try composeStory(&a)
  }
  if kind=="group"{
   guard let children=a["kids"] as? [Obj] else{throw Issue("图层组缺少内容。")}
   a["kids"]=try children.map{try node($0,depth:depth+1)}
  }else if kind=="bitmap"{
   if let index=a.removeValue(forKey:"imageIndex") as? Int{
    a["asset"]=try materialize(index);a.removeValue(forKey:"data");return a
   }
   let key="layer-\(count).png";try pngData(a.removeValue(forKey:"data")).write(to:dir.child(key));a["asset"]=key
  }else if kind=="svg"{
   guard let xml=a.removeValue(forKey:"xml") as? String else{throw Issue("缺少矢量数据。")}
   if let backup=a.removeValue(forKey:"backup"){
    let png="fallback-\(count).png";try pngData(backup).write(to:dir.child(png));a["fallbackAsset"]=png
   }
   do{try validateSVG(xml)}catch{
    if let key=a["fallbackAsset"] as? String{a["kind"]="bitmap";a["asset"]=key;revised.append("复杂矢量使用备用图");return a}
    throw error
   }
   if let spec=vectorSpec(xml){a["native"]=spec}
   let key="vector-\(count).svg";try Data(xml.utf8).write(to:dir.child(key));a["asset"]=key
  }
  return a
 }
 if let o=input{
  guard o["source"] as? String=="figma" else{throw Issue("该文件来自 AI，请从 Figma 插件导入。")}
  try validateBoards(o)
  let all=pages(o),printJob=d["printPlan"] != nil
  var prepared=[Obj](),records=[String](),nLive=0,nTotal=0,hasCounts=true
  for (i,b) in all.enumerated(){
   let raw=try pngData(b["ref"])
   proof=nil;proofBytes=raw;proofWidth=b["w"] as! Double
   let key=i==0 ? "source.png":"source-\(i).png"
   try raw.write(to:dir.child(key))
   var page:Obj=["name":b["name"] as? String ?? "Artboard","w":proofWidth,"h":b["h"]!,"ref":true,"outputScale":output[i].scale,
                 "kids":try (b["kids"] as! [Obj]).map{try node($0,depth:0)}]
   if let live=b["liveText"] as? Int,let total=b["sourceText"] as? Int,(0...10000).contains(live),(0...10000).contains(total){nLive+=live;nTotal+=total}else{hasCounts=false}
   if printJob{
    guard let p=PrintPlan(b) else{throw Issue("第 \(i+1) 个画板不符合出血尺寸。")}
    page["printPlan"]=p.settings
   }
   if all.count>1{records.append("画板 \(i+1) · "+(page["name"] as! String))}
   records += (b["notes"] as? [String] ?? []).filter{!$0.contains("矢量交由 AI 的 SVG 引擎解释") && !$0.contains("拆为可编辑文字行")}
   prepared.append(page)
  }
  if prepared.count>1{
   d["boards"]=prepared;d.removeValue(forKey:"kids");d["w"]=prepared[0]["w"];d["h"]=prepared[0]["h"]
   if hasCounts{d["liveText"]=nLive;d["sourceText"]=nTotal}else{d.removeValue(forKey:"liveText");d.removeValue(forKey:"sourceText")}
  }else{
   d.removeValue(forKey:"boards");d["kids"]=prepared[0]["kids"];d["w"]=prepared[0]["w"];d["h"]=prepared[0]["h"]
  }
  d["ref"]=true;d.removeValue(forKey:"handoff")
  d["notes"]=records+revised+["内嵌原图 \(assetKeys.count) 张（已去重）"]
  if let plan=plan,d["printPlan"] != nil {
   let blank=template.deletingLastPathComponent().child("Bleed3.ai")
   let folder=dir.child("Assets")
   try fm.createDirectory(at:folder,withIntermediateDirectories:false)
   try fm.copyItem(at:blank,to:folder.child("Bleed3.ai"))
   d["notes"]=(d["notes"] as? [String] ?? [])+[(all.count>1 ? "首个画板成品 ":"成品 ")+plan.description+" · 原稿已含四边各 3 mm 出血 · 10 px/mm"]
  }

 }
 var data=String(decoding:try JSONSerialization.data(withJSONObject:d,options:[.withoutEscapingSlashes]),as:UTF8.self)
 data=data.replacingOccurrences(of:"\u{2028}",with:"\\u2028").replacingOccurrences(of:"\u{2029}",with:"\\u2029")
 let js=try String(contentsOf:template,encoding:.utf8).replacingOccurrences(of:"/*CONFIG*/null",with:data)
 // ExtendScript's default encoding depends on locale, version and launch method.
 // Emit plain ASCII with lossless UTF-16 escapes for all non-ASCII string content.
 var ascii=Data(capacity:js.utf8.count)
 let hex=Array("0123456789abcdef".utf8)
 for u in js.utf16{
  if u<128{ascii.append(UInt8(u));continue}
  ascii.append(92);ascii.append(117)
  for shift in [12,8,4,0]{ascii.append(hex[Int((u>>shift)&15)])}
 }
 try ascii.write(to:j.script,options:.atomic)
 return j
}
struct Difference{
 var image:NSImage;var score:String
}
func compare(_ a:URL,_ b:URL)throws ->Difference{
 func bitmap(_ u:URL)throws->CGImage{
  guard let s=CGImageSourceCreateWithURL(u as CFURL,nil),let img=CGImageSourceCreateImageAtIndex(s,0,nil)else{throw Issue("无法读取 PNG 校样。")};return img
 }
 return try compareImages(bitmap(a),bitmap(b))
}
func renderPage(_ ai:URL,_ index:Int,reference:Data)throws ->(NSImage,Difference){
 guard let pdf=CGPDFDocument(ai as CFURL),let page=pdf.page(at:index+1),
       let src=CGImageSourceCreateWithData(reference as CFData,nil),
       let original=CGImageSourceCreateImageAtIndex(src,0,nil),original.width*original.height<=20_000_000,
       let ctx=CGContext(data:nil,width:original.width,height:original.height,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)
 else{throw Issue("无法读取 AI 的兼容页面校样。")}
 let rect=CGRect(x:0,y:0,width:original.width,height:original.height)
 ctx.clear(rect);ctx.interpolationQuality = .high
 let box=page.getBoxRect(.bleedBox)
 guard box.width>0,box.height>0,page.rotationAngle==0 else{throw Issue("画板范围异常，请在 Illustrator 中检查。")}
 ctx.scaleBy(x:rect.width/box.width,y:rect.height/box.height)
 ctx.translateBy(x:-box.minX,y:-box.minY)
 ctx.drawPDFPage(page)
 guard let im=ctx.makeImage() else{throw Issue("无法绘制 AI 校样。")}
 return (NSImage(cgImage:im,size:rect.size),try compareImages(original,im))
}
func compareImages(_ x:CGImage,_ y:CGImage)throws->Difference{
 let w=x.width,h=x.height
 guard w==y.width && h==y.height && w*h<=20000000 else{throw Issue("校样像素尺寸不同或过大，不能逐像素比较。")}
 let rgb=CGColorSpace(name:CGColorSpace.sRGB)!
 func values(_ im:CGImage)->[UInt8]{
  var bytes=[UInt8](repeating:0,count:w*h*4)
  bytes.withUnsafeMutableBytes{buf in
   let ctx=CGContext(data:buf.baseAddress,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:rgb,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
   ctx.draw(im,in:CGRect(x:0,y:0,width:w,height:h))
  }
  return bytes
 }
 var first=values(x);let second=values(y)
 var different=0
 for i in stride(from:0,to:first.count,by:4){
  var diff=0
  for k in i..<i+4{diff=max(diff,abs(Int(first[k])-Int(second[k])))}
  if diff>8{different+=1;first[i]=255;first[i+1]=UInt8(max(24,180-diff));first[i+2]=92}
  else{first[i]=31;first[i+1]=30;first[i+2]=46}
  first[i+3]=255
 }
 let ref=CGImage(width:w,height:h,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:w*4,space:rgb,bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue),provider:CGDataProvider(data:Data(first) as CFData)!,decode:nil,shouldInterpolate:false,intent:.defaultIntent)!
 let percent=100*Double(different)/Double(w*h)
 return Difference(image:NSImage(cgImage:ref,size:NSSize(width:w,height:h)),score:String(format:"差异像素 %.2f%%  ·  %d / %d  ·  通道差值 > 8",percent,different,w*h))
}
