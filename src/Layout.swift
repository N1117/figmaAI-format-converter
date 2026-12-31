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
 func ink(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ size:Double,leading:Double?=nil)->[CGRect]{
  let l=max(0,Int(x*scale)),r=min(width,Int((x+w)*scale)),t=max(0,Int(y*scale)),b=min(height,Int((y+h)*scale))
  guard r>l,t<b,(r-l)*(b-t)<8000000 else{return []}
  let bg=4*(width*t+l)
  var rows=[CGRect]()
  // Diacritics can sit as close to the preceding line as to their own
  // capitals. Keep a clear gap at a known line boundary, even if narrow.
  let step=leading ?? 0
  let grid=step>=size && step<=size*2 && h>=step*1.8 && abs(h/step-(h/step).rounded())<0.08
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
    if let last=rows.last,a.minY-last.maxY<=size*0.15{
     let boundary=grid && a.minY-last.maxY>0.5/scale && last.height>size*0.65 &&
       abs(a.minY-step*Double(rows.count))<step*0.12
     if boundary{rows.append(a)}else{rows[rows.count-1]=last.union(a)}
    }else{rows.append(a)}
   }
  }
  return rows
 }
 func recover(_ a:Obj)->[Obj]?{
  guard let value=a["value"] as? String, value.utf16.count<5000,let runs=a["runs"] as? [Obj],
    let size=runs.first?["size"] as? Double,size.isFinite,size*scale>=10,
    let x=a["x"] as? Double,let y=a["y"] as? Double,let w=a["w"] as? Double,let h=a["h"] as? Double,h>size*1.45,
    a["align"] as? String=="LEFT",runs.allSatisfy({$0["size"] as? Double==size}) else{return nil}
  let bands=ink(x,y,w,h,size,leading:runs.first?["leading"] as? Double)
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
    for j in start+1..<last where breaks.containsCode(source.character(at:j)) && ![0x00A0,0x202F].contains(source.character(at:j)){ends.append(j)}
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
   let baseline=Double(band.midY+bounds.midY)
   rows.append(["x":0.0,"y":baseline,"value":sub,"start":start,"inkWidth":band.width])
   start=stop
  }
  guard source.substring(from:start).trimmingCharacters(in:breaks).isEmpty else{return nil}
  if let step=runs.first?["leading"] as? Double,step>0,abs(h-step*Double(rows.count))<=1,
     runs.allSatisfy({$0["leading"] as? Double==step}){
   let origins=rows.enumerated().map{($0.element["y"] as! Double)-Double($0.offset)*step}
   let y=origins.reduce(0,+)/Double(rows.count)
   if origins.allSatisfy({abs($0-y)<size*0.12}){
    for i in rows.indices{rows[i]["y"]=y+Double(i)*step}
   }
  }
  return rows
 }

 // Pre-0.9.1 files recorded a warning instead of the actual case style.
 // Only infer a change if the unmodified string fails, one alternative
 // fits every line and the UTF-16 indices of all style runs stay valid.
 func recoverStory(_ node:inout Obj,caseHint:Bool)->Int?{
  if let rows=recover(node){node["rows"]=rows;return rows.count}
  guard caseHint,let text=node["value"] as? String,text.utf16.count<5000 else{return nil}
  var match:Obj?
  for value in [text.uppercased(),text.lowercased()] where value != text{
   guard text.utf16.count==value.utf16.count,text.unicodeScalars.count==value.unicodeScalars.count,
         zip(text.unicodeScalars,value.unicodeScalars).allSatisfy({$0.utf16.count==$1.utf16.count}) else{continue}
   var test=node;test["value"]=value
   guard let rows=recover(test) else{continue}
   if match != nil{return nil}
   test["rows"]=rows;match=test
  }
  guard let found=match else{return nil}
  node=found;return (found["rows"] as? [Obj])?.count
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

// Illustrator applies opacity to a point-text frame. Preserve the brightest
// run's opacity and compensate the other character colors against the local
// backdrop. For a flat backdrop B, A*(q*C+(1-q)*B)+(1-A)*B is the source
// composition when q=runAlpha/A. This keeps one editable story and its styles.
extension ProofLayout{
 // For single-line outlines, measure separated columns of ink against a
 // uniform backdrop. One cluster may contain overlapping glyphs or accents.
 func outlineColumns(_ a:Obj)->[[Double]]?{
  guard let runs=a["runs"] as? [Obj],runs.count==1,a["stroke"]==nil,
        let rows=a["rows"] as? [Obj],rows.count==1,
        let r=runs.first,r["gradient"]==nil,let size=r["size"] as? Double,size*scale>=32,
        let color=r["fill"] as? [Double],color.count>=3,
        let x=a["x"] as? Double,let y=a["y"] as? Double,let w=a["w"] as? Double,let h=a["h"] as? Double,
        h<1.65*size,w>size*2,w*scale<=10000,h*scale<1500,x>=0,y>=0,
        x+w<=Double(width)/scale,y+h<=Double(height)/scale,
        let bg=backdrop(a),bg.stable else{return nil}
  let channel=(0..<3).max{abs(color[$0]-bg.rgb[$0])<abs(color[$1]-bg.rgb[$1])}!
  let contrast=(color[channel]-bg.rgb[channel])*paintOpacity(color)*(a["alpha"] as? Double ?? 1)
  guard abs(contrast)>80 else{return nil}
  let top=Int(ceil(y*scale)),bottom=Int((y+h)*scale)
  guard top<bottom else{return nil}
  var columns=[[Double]](),on=false
  for col in Int(ceil(x*scale))..<Int((x+w)*scale){
   let ink=(top..<bottom).contains{row in
    (Double(data[4*(width*row+col)+channel])-bg.rgb[channel])/contrast>0.5
   }
   if ink{
    if !on{columns.append([Double(col)/scale-x,0])}
    columns[columns.count-1][1]=Double(col+1)/scale-x
   }
   on=ink
  }
  return (3...96).contains(columns.count) ? columns:nil
 }
 func backdrop(_ a:Obj)->(rgb:[Double],stable:Bool)?{
  guard let x=a["x"] as? Double,let y=a["y"] as? Double,let w=a["w"] as? Double,let h=a["h"] as? Double else{return nil}
  let l=max(0,Int(ceil(x*scale))),r=min(width,Int(floor((x+w)*scale)))
  let t=max(0,Int(ceil(y*scale))),b=min(height,Int(floor((y+h)*scale)))
  guard l<r,t<b else{return nil}
  var bins=[Int:(count:Int,red:Int,green:Int,blue:Int)](),count=0
  let dx=max(1,(r-l)/160),dy=max(1,(b-t)/80)
  for v in stride(from:t,to:b,by:dy){
   for u in stride(from:l,to:r,by:dx){
    let i=4*(v*width+u)
    count+=1
    guard data[i+3]>=250 else{continue}
    let red=Int(data[i]),green=Int(data[i+1]),blue=Int(data[i+2])
    let key=((red>>3)<<10)|((green>>3)<<5)|(blue>>3)
    let prev=bins[key] ?? (0,0,0,0)
    bins[key]=(prev.0+1,prev.1+red,prev.2+green,prev.3+blue)
   }
  }
  guard let best=bins.max(by:{$0.value.count==$1.value.count ? $0.key>$1.key:$0.value.count<$1.value.count})?.value,
        bins.values.reduce(0,{$0+$1.count})>count/2 else{return nil}
  return ([best.red,best.green,best.blue].map{Double($0)/Double(best.count)},best.count*3>=count)
 }
}
private func paintOpacity(_ fill:[Double])->Double{
 fill.count>=4 ? max(0,min(1,fill[3])):1
}
func hasMixedAlpha(_ node:Obj)->Bool{
 guard let runs=node["runs"] as? [Obj],let first=runs.first?["fill"] as? [Double] else{return false}
 let a=paintOpacity(first)
 if let s=node["stroke"] as? [Double],abs(paintOpacity(s)-a)>0.00001{return true}
 return runs.contains{abs(paintOpacity($0["fill"] as? [Double] ?? [])-a)>0.00001}
}
func matchTextOpacity(_ node:inout Obj,backdrop:[Double])throws{
 guard var runs=node["runs"] as? [Obj],backdrop.count==3,let value=node["value"] as? String else{throw Issue("文字分段缺少颜色。")}
 let ink=node["stroke"] as? [Double]
 let maxAlpha=max(ink.map(paintOpacity) ?? 0,runs.map{paintOpacity($0["fill"] as? [Double] ?? [])}.max() ?? 0)
 guard maxAlpha>0 else{return}
 var samples=node["samples"] as? Obj
 func match(_ rgb:[Double],_ opacity:Double)->[Double]{
  let ratio=opacity/maxAlpha
  return (0..<3).map{max(0,min(255,backdrop[$0]+(rgb[$0]-backdrop[$0])*ratio))}
 }
 let length=value.utf16.count
 for i in runs.indices{
  guard let c=runs[i]["fill"] as? [Double],c.count>=3 else{throw Issue("无法读取高亮文字的颜色。")}
  let alpha=paintOpacity(c)
  runs[i]["fill"]=match(c,alpha)+[maxAlpha]
  if samples != nil,let lo=runs[i]["start"] as? Int,let hi=runs[i]["end"] as? Int,lo>=0,hi>lo,hi<=length{
   for j in lo..<hi{
    if let sample=samples?[String(j)] as? [Int],sample.count>=3{samples?[String(j)]=match(sample.map(Double.init),alpha)}
   }
  }
 }
 if let s=ink,s.count>=3{node["stroke"]=match(s,paintOpacity(s))+[maxAlpha]}
 node["runs"]=runs
 if let samples=samples{node["samples"]=samples}
}
