import CoreText
import AppKit

// Legacy .layerport files may lack line positions for styled paragraphs.
// Recover line breaks only when the original proof shows separable text on a flat background.
// Never rasterize the letters: all content, styling and ranges come from the document.
struct ProofLayout{
 let width:Int, height:Int, scale:Double, data:[UInt8]
 init?(_ bytes:Data,_ w:Double){
  guard let s=CGImageSourceCreateWithData(bytes as CFData,nil),let im=CGImageSourceCreateImageAtIndex(s,0,nil),im.width*im.height<=20000000 else{return nil}
  let W=im.width,H=im.height
  width=W;height=H;scale=Double(W)/w
  var rgba=[UInt8](repeating:0,count:W*H*4)
  let ok=rgba.withUnsafeMutableBytes{ b->Bool in
   guard let c=CGContext(data:b.baseAddress,width:W,height:H,bitsPerComponent:8,bytesPerRow:W*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else{return false}
   c.draw(im,in:CGRect(x:0,y:0,width:W,height:H));return true
  }
  guard ok else{return nil};data=rgba
 }
 func ink(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ size:Double)->[CGRect]{
  let l=max(0,Int(x*scale)),r=min(width,Int((x+w)*scale)),t=max(0,Int(y*scale)),b=min(height,Int((y+h)*scale))
  guard r>l,t<b,(r-l)*(b-t)<8000000 else{return []}
  let bg=4*(width*t+l)
  var rows=[CGRect]()
  for v in t..<b{
   var lo=r,hi=l-1,n=0
   for u in l..<r{
    let j=4*(v*width+u)
    if abs(Int(data[j])-Int(data[bg]))>44 || abs(Int(data[j+1])-Int(data[bg+1]))>44 || abs(Int(data[j+2])-Int(data[bg+2]))>44 || abs(Int(data[j+3])-Int(data[bg+3]))>44{
     lo=min(u,lo);hi=u;n+=1
    }
   }
   if Double(n)>Double(r-l)*0.95{return []}
   if lo<=hi{
    let a=CGRect(x:Double(lo)/scale-x,y:Double(v)/scale-y,width:Double(hi-lo+1)/scale,height:1/scale)
    if let last=rows.last,a.minY-last.maxY<=size*0.15{rows[rows.count-1]=last.union(a)}else{rows.append(a)}
   }
  }
  return rows
 }
 func recover(_ a:Obj)->[Obj]?{
  guard let value=a["value"] as? String, value.utf16.count<5000,let runs=a["runs"] as? [Obj],
    let size=runs.first?["size"] as? Double,size.isFinite,size*scale>=10,
    let x=a["x"] as? Double,let y=a["y"] as? Double,let w=a["w"] as? Double,let h=a["h"] as? Double,h>size*1.45,
    a["align"] as? String=="LEFT",runs.allSatisfy({$0["size"] as? Double==size}) else{return nil}
  let bands=ink(x,y,w,h,size)
  guard (2...200).contains(bands.count),bands.allSatisfy({$0.height>0.35*size && $0.height<1.28*size && $0.minX<0.7*size}) else{return nil}
  let source=value as NSString,full=NSMutableAttributedString(string:value)
  for r in runs{
   guard let start=r["start"] as? Int,let end=r["end"] as? Int,start>=0,end>start,end<=source.length,
    let family=r["family"] as? String,let style=r["style"] as? String else{return nil}
   let name=family.replacingOccurrences(of:" ",with:"")+"-"+style.replacingOccurrences(of:" ",with:"")
   let base=CTFontCreateWithName(name as CFString,size,nil)
   let descriptor=CTFontDescriptorCreateCopyWithVariation(CTFontCopyFontDescriptor(base),NSNumber(value:0x6f70737a),14)
   let font=CTFontCreateCopyWithAttributes(base,size,nil,descriptor)
   full.addAttribute(.font,value:font,range:NSRange(location:start,length:end-start))
   if let k=r["tracking"] as? Double,k != 0{full.addAttribute(.kern,value:k*size/1000,range:NSRange(location:start,length:end-start))}
  }
  var rows=[Obj](),start=0
  let breaks=CharacterSet.whitespacesAndNewlines
  for (index,band) in bands.enumerated(){
   while start<source.length && breaks.containsCode(source.character(at:start)){start+=1}
   guard start<source.length else{return nil}
   var best=Double.infinity,stop=start,bounds=CGRect.zero
   let rest=NSRange(location:start,length:source.length-start)
   let split=source.rangeOfCharacter(from:.newlines,options:[],range:rest)
   let last=split.location==NSNotFound ? source.length:split.location
   guard last>start else{return nil}
   var ends=[Int]()
   if index != bands.count-1{
    for j in start+1..<last where breaks.containsCode(source.character(at:j)){ends.append(j)}
   }
   ends.append(last)
   for end in ends{
    let l=CTLineCreateWithAttributedString(full.attributedSubstring(from:NSRange(location:start,length:end-start)))
    let rect=CTLineGetBoundsWithOptions(l,.useGlyphPathBounds)
    let delta=abs(rect.width-band.width)
    if delta<best{best=delta;stop=end;bounds=rect}
    if rect.width>band.width+max(size*2,w*0.09){break}
   }
   guard stop>start,best<max(0.09*band.width,size*0.48),abs(bounds.height-band.height)<size*0.3 else{return nil}
   let sub=source.substring(with:NSRange(location:start,length:stop-start))
   let baseline=band.midY+bounds.midY
   rows.append(["x":0,"y":baseline,"value":sub,"start":start,"inkWidth":band.width])
   start=stop
  }
  guard source.substring(from:start).trimmingCharacters(in:breaks).isEmpty else{return nil}
  return rows
 }
}
private extension CharacterSet{
 func containsCode(_ c:unichar)->Bool{guard let s=Unicode.Scalar(c) else{return false};return contains(s)}
}

// Illustrator character fills are solid. Evaluate the Figma gradient at actual
// glyph advances without replacing text by a path, a mask or a bitmap.
func addGradientSamples(_ node:inout Obj){
 guard let runs=node["runs"] as? [Obj],runs.contains(where:{$0["gradient"] != nil}),
       let value=node["value"] as? String,let w=node["w"] as? Double,let h=node["h"] as? Double,
       w>0,h>0,value.utf16.count<=10000 else{return}
 let rows=node["rows"] as? [Obj] ?? [["value":value,"start":0,"x":0.0,"y":h*0.8]]
 var samples=[String:[Int]]()
 for row in rows {
  guard let text=row["value"] as? String,!text.isEmpty else{continue}
  let offset=row["start"] as? Int ?? 0
  let str=NSMutableAttributedString(string:text)
  for r in runs {
   guard let start=r["start"] as? Int,let end=r["end"] as? Int,let size=r["size"] as? Double,size>0,
         let family=r["family"] as? String,let style=r["style"] as? String else{continue}
   let a=max(0,start-offset),b=min(str.length,end-offset)
   if a>=b{continue}
   let name=(family+"-"+style).replacingOccurrences(of:" ",with:"")
   let f=CTFontCreateWithName(name as CFString,size,nil)
   let kern=(r["tracking"] as? Double ?? 0)*size/1000
   str.addAttributes([.font:f,.kern:kern],range:NSRange(location:a,length:b-a))
  }
  let line=CTLineCreateWithAttributedString(str)
  for r in runs {
   guard let start=r["start"] as? Int,let end=r["end"] as? Int,let size=r["size"] as? Double,
         let g=r["gradient"] as? Obj,let m=g["axis"] as? [Double],m.count==3,
         let raw=g["stops"] as? [Obj],raw.count<=128 else{continue}
   let stops=raw.compactMap{stop -> (Double,[Double])? in
    guard let u=stop["at"] as? Double,let c=stop["color"] as? [Double],c.count>=3,c.allSatisfy({abs($0)<=256}) else{return nil}
    return (u,c)
   }.sorted{$0.0<$1.0}
   let a=max(0,start-offset),b=min(str.length,end-offset)
   guard a<b,stops.count>=2 else{continue}
   let y=((row["y"] as? Double ?? h*0.8)-0.35*size)/h
   for i in a..<b {
    let left=CTLineGetOffsetForStringIndex(line,i,nil),right=CTLineGetOffsetForStringIndex(line,i+1,nil)
    let x=((row["x"] as? Double ?? 0.0)+(left+right)/2)/w
    let t=max(0,min(1,m[0]*x+m[1]*y+m[2]))
    let j=max(1,stops.firstIndex(where:{$0.0>=t}) ?? stops.count-1)
    let p=stops[j-1],q=stops[j],mix=max(0,min(1,(t-p.0)/max(0.00001,q.0-p.0)))
    samples[String(i+offset)]=(0..<3).map{channel in Int((p.1[channel]*(1-mix)+q.1[channel]*mix).rounded())}
   }
  }
 }
 if !samples.isEmpty{node["samples"]=samples}
}

// Preserve the source text node as one editable Illustrator story. Figma's
// SVG fragments and style runs are indexed in UTF-16, including stripped spaces.
func composeStory(_ a:inout Obj) throws {
 guard let rows=a["rows"] as? [Obj],rows.count>1,
       let source=a["value"] as? String, let runs=a["runs"] as? [Obj] else{return}
 let ns=source as NSString, samples=a["samples"] as? Obj
 var newSamples=Obj(),parts=[String](),spans=[Obj](),dest=0,lastEnd=0,previousY=0.0
 var lastRun = -1
 for (i,q) in rows.enumerated(){
  guard let value=q["value"] as? String,let y=q["y"] as? Double,let x=q["x"] as? Double,abs(x)<1e6,abs(y)<1e6 else{return}
  let start=(q["start"] as? Int) ?? ns.range(of:value,options:[],range:NSRange(location:lastEnd,length:ns.length-lastEnd)).location
  guard start>=lastEnd,start<=ns.length,value.utf16.count<=ns.length-start,
        ns.substring(with:NSRange(location:start,length:value.utf16.count))==value else{return}
  let rawEnd=start+value.utf16.count
  let line=value.replacingOccurrences(of:"[ \\t\\r\\n]+$",with:"",options:.regularExpression)
  let length=line.utf16.count,dy=y-previousY
  guard length>0,i==0 || dy>0 else{return}
  if i>0{dest+=1}
  let begin=dest
  for (index,run) in runs.enumerated(){
   let lo=max(start,run["start"] as? Int ?? 0),hi=min(start+length,run["end"] as? Int ?? 0)
   if hi<=lo{continue}
   var r=run
   if i>0{r["leading"]=dy}
   else if let next=rows[1]["y"] as? Double,next>y{r["leading"]=next-y}
   let leading=r["leading"] as? Double ?? 0
   if index==lastRun,let last=spans.last,abs((last["leading"] as? Double ?? 0)-leading)<0.02{
    spans[spans.count-1]["end"]=begin+hi-start
   }else{
    r["start"]=begin+lo-start;r["end"]=begin+hi-start;spans.append(r)
   }
   lastRun=index
  }
  if let samples=samples{
   for j in 0..<length{if let c=samples[String(j+start)]{newSamples[String(j+dest)]=c}}
  }
  parts.append(line);dest+=length;lastEnd=rawEnd;previousY=y
 }
 guard !spans.isEmpty else{return}
 let text=parts.joined(separator:"\r")
 guard text.filter({!$0.isWhitespace})==source.filter({!$0.isWhitespace}) else{return}
 a["value"]=text;a["runs"]=spans;a["joined"]=true
 if samples != nil{a["samples"]=newSamples}
}
