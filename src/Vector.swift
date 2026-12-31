import Foundation
import CoreGraphics

// Convert plain Figma path SVGs to Illustrator path points. Nontrivial appearances
// are left for Illustrator's native SVG importer. A knot is [x,y,inX,inY,outX,outY].
private struct BezierReader {
 private var tokens:[String]
 private var i=0
 private var point=CGPoint.zero
 private var knots=[[Double]]()
 private var subpaths=[Obj]()
 private var quadratic:CGPoint?
 private var command=""
 private var relative=false
 private var previous=""
 private var malformed:Issue{ Issue("未支持的路径指令") }
 init(_ path:String)throws{
  let regex=try NSRegularExpression(pattern:#"[a-zA-Z]|[+\-]?(?:[0-9]*\.[0-9]+|[0-9]+\.?)(?:[Ee][+\-]?[0-9]+)?"#)
  let ns=path as NSString
  let parts=regex.matches(in:path,range:NSRange(location:0,length:ns.length))
  guard parts.count<180000 else{throw Issue("路径过长")}
  tokens=parts.map{ns.substring(with:$0.range)}
 }
 private mutating func number() throws ->Double{
  guard i<tokens.count,let v=Double(tokens[i]),v.isFinite,abs(v)<1000000 else{throw malformed}
  i+=1;return v
 }
 private mutating func xy()throws ->CGPoint{
  let x=try number(),y=try number()
  return CGPoint(x:x+(relative ? point.x:0),y:y+(relative ? point.y:0))
 }
 private mutating func add(_ p:CGPoint,_ control1:CGPoint?=nil,_ control2:CGPoint?=nil){
  if let b=control1,!knots.isEmpty{knots[knots.count-1][4]=b.x;knots[knots.count-1][5]=b.y}
  let c=control2 ?? p
  knots.append([p.x,p.y,c.x,c.y,p.x,p.y]);point=p
 }
 private mutating func finish(_ close:Bool)throws{
  if knots.isEmpty{return}
  if close{
   point=CGPoint(x:knots[0][0],y:knots[0][1])
   if knots.count>2,let end=knots.last,abs(point.x-end[0])<0.00001,abs(point.y-end[1])<0.00001{
    knots[0][2]=end[2];knots[0][3]=end[3];knots.removeLast()
   }
  }
  guard knots.count>1,knots.count<30000 else{throw malformed}
  subpaths.append(["closed":close,"knots":knots]);knots=[]
 }
 mutating func parse() throws ->[Obj]{
  while i<tokens.count{
   let t=tokens[i]
   if t.first?.isLetter==true{relative=t.lowercased()==t;command=t.uppercased();i+=1}
   guard command=="M" || !knots.isEmpty else{throw malformed}
   switch command{
   case "M":
    try finish(false);let p=try xy();add(p);command="L"
   case "L":let p=try xy();add(p)
   case "H":let x=try number();add(CGPoint(x:x+(relative ? point.x:0),y:point.y))
   case "V":let y=try number();add(CGPoint(x:point.x,y:y+(relative ? point.y:0)))
   case "C","S":
    var p=point
    if command=="C"{p=try xy()}
    else if let k=knots.last,previous=="C" || previous=="S"{p=CGPoint(x:2*point.x-k[4],y:2*point.y-k[5])}
    let q=try xy(),d=try xy();add(d,p,q)
   case "Q","T":
    var p=point
    if command=="Q"{p=try xy()}
    else if let q=quadratic{p=CGPoint(x:point.x*2-q.x,y:point.y*2-q.y)}
    let d=try xy()
    add(d,CGPoint(x:(point.x+2*p.x)/3,y:(point.y+2*p.y)/3),CGPoint(x:(d.x+2*p.x)/3,y:(d.y+2*p.y)/3));quadratic=p
   case "Z":try finish(true);command=""
   default:throw malformed
   }
   if command != "Q" && command != "T"{quadratic=nil}
   previous=command
  }
  try finish(false);guard !subpaths.isEmpty else{throw malformed};return subpaths
 }
}

private func solid(_ s:String)->[Int]?{
 let key=s.trimmingCharacters(in:.whitespacesAndNewlines).lowercased()
 if key=="black"{return [0,0,0]}
 if key=="white"{return [255,255,255]}
 guard key.first=="#" else{return nil}
 var d=String(key.dropFirst())
 if d.count==3{d=d.map{String($0)+String($0)}.joined()}
 guard d.count==6,let i=Int(d,radix:16) else{return nil}
 return [i>>16,(i>>8)&255,i&255]
}

// Illustrator may report stale visibleBounds while creating a compound
// path on a subsequent artboard. Fit filled artwork once in source space.
private func fitFill(_ parts:[Obj],_ size:CGSize)->[Obj]?{
 guard size.width>0,size.height>0 else{return nil}
 let path=CGMutablePath()
 for part in parts{
  guard let knots=part["knots"] as? [[Double]],let first=knots.first else{return nil}
  path.move(to:CGPoint(x:first[0],y:first[1]))
  var prev=first
  for k in knots.dropFirst() + (part["closed"] as? Bool == true ? [first]:[]){
   path.addCurve(to:CGPoint(x:k[0],y:k[1]),control1:CGPoint(x:prev[4],y:prev[5]),control2:CGPoint(x:k[2],y:k[3]))
   prev=k
  }
 }
 let box=path.boundingBoxOfPath
 guard box.width>0.000001,box.height>0.000001 else{return nil}
 return parts.map{part in
  var out=part
  out["knots"]=(part["knots"] as! [[Double]]).map{k -> [Double] in
   var v=k
   for i in [0,2,4]{
    v[i]=(k[i]-Double(box.minX))*Double(size.width/box.width)
    v[i+1]=(k[i+1]-Double(box.minY))*Double(size.height/box.height)
   }
   return v
  }
  return out
 }
}
func vectorSpec(_ xml:String,fit:CGSize?=nil)->Obj?{
 guard let svg=try? XMLDocument(xmlString:xml,options:[.nodeLoadExternalEntitiesNever]).rootElement(),svg.name=="svg" else{return nil}
 let elements=(svg.children ?? []).compactMap{$0 as? XMLElement}
 guard elements.count==1,let path=elements.first,path.name=="path" else{return nil}
 let valid=Set(["width","height","xmlns","viewBox","id","d","fill","fill-rule","clip-rule","stroke","stroke-linecap","stroke-linejoin","stroke-width","opacity","stroke-opacity","fill-opacity","stroke-miterlimit"])
 for el in [svg,path]{
  for a in el.attributes ?? [] where !valid.contains(a.name ?? ""){return nil}
 }
 func attr(_ key:String)->String?{path.attribute(forName:key)?.stringValue ?? svg.attribute(forName:key)?.stringValue}
 guard let d=attr("d"),var parser=try? BezierReader(d),let parts=try? parser.parse() else{return nil}
 let fill=attr("fill") ?? "black", stroke=attr("stroke") ?? "none"
 let alpha=Double(attr("opacity") ?? "1") ?? 1
 let fa=Double(attr("fill-opacity") ?? "1") ?? 1,sa=Double(attr("stroke-opacity") ?? "1") ?? 1
 if fill != "none" && stroke != "none" && abs(fa-sa)>0.0001{return nil}
 var obj:Obj=["parts":parts,"even":attr("fill-rule")=="evenodd","opacity":alpha*(fill=="none" ? sa:fa)]
 if fill != "none"{guard let c=solid(fill) else{return nil};obj["fill"]=c}
 if stroke != "none"{
  guard let c=solid(stroke),let w=Double(attr("stroke-width") ?? "1"),w.isFinite,w>0 else{return nil}
  obj["stroke"]=c;obj["width"]=w;obj["cap"]=attr("stroke-linecap") ?? "butt";obj["join"]=attr("stroke-linejoin") ?? "miter"
 }
 if obj["stroke"]==nil,let size=fit,let fitted=fitFill(parts,size){
  obj["parts"]=fitted;obj["fitted"]=true
 }
 return obj["fill"] != nil || obj["stroke"] != nil ? obj:nil
}

func clipGeometry(_ clip:Obj)throws ->Obj {
 var c=clip
 c.removeValue(forKey:"parts")
 guard let path=c.removeValue(forKey:"path") as? String else{return c}
 guard let m=c.removeValue(forKey:"matrix") as? [Double],m.count==6,m.allSatisfy({abs($0)<1e6}) else{throw Issue("缺少蒙版坐标。")}
 var reader=try BezierReader(path)
 let parts=try reader.parse()
 guard !parts.isEmpty,parts.count<=512 else{throw Issue("蒙版路径数量异常。")}
 c["parts"]=try parts.map{p -> [[Double]] in
  guard let knots=p["knots"] as? [[Double]] else{throw Issue("蒙版路径不完整。")}
  return try knots.map{k in
   var r=[Double]()
   for i in [0,2,4]{
    let x=k[i],y=k[i+1]
    r.append(m[0]*x+m[1]*y+m[2]);r.append(m[3]*x+m[4]*y+m[5])
   }
   guard r.allSatisfy({abs($0)<1e6}) else{throw Issue("蒙版坐标超出范围。")}
   return r
  }
 }
 return c
}

// Illustrator's path stroke is centered. Compute that centerline here, in
// source units, independently of any clip path, fill geometry or page scale.
func strokeGeometry(_ z:Obj)throws->Obj?{
 guard let kind=z["kind"] as? String,["rect","ellipse"].contains(kind),z["stroke"] is [Any] else{return nil}
 guard let weight=z["weight"] as? Double,weight>0,weight.isFinite,weight<1e6,
       let x=z["x"] as? Double,let y=z["y"] as? Double,
       let w=z["w"] as? Double,let h=z["h"] as? Double,min(w,h)>0 else{throw Issue("描边缺少有效的宽度或路径。")}
 let inset:Double
 switch z["align"] as? String {
 case "INSIDE":inset=weight/2
 case "OUTSIDE":inset = -weight/2
 default:inset=0
 }
 let r=max(0,min(z["radius"] as? Double ?? 0,min(w,h)/2))
 if inset>0 && weight*2>=min(w,h) && (z["dash"] as? [Double] ?? []).isEmpty{
  return ["x":x,"y":y,"w":w,"h":h,"radius":r,"solid":true]
 }
 return ["x":x+inset,"y":y+inset,"w":max(0.001,w-2*inset),"h":max(0.001,h-2*inset),
         "radius":r>0 ? max(0,r-inset):0]
}
