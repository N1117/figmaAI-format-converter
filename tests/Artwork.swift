import Foundation
import AppKit
import CoreText
@main struct Artwork{
 static func main()throws{
 let rgb=CGColorSpace(name:CGColorSpace.sRGB)!
 func draw(_ w:Int,_ h:Int,_ paint:(CGContext)->Void)->Data{
 let ctx=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:rgb,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
 ctx.translateBy(x:0,y:CGFloat(h));ctx.scaleBy(x:1,y:-1)
 paint(ctx)
 return NSBitmapImageRep(cgImage:ctx.makeImage()!).representation(using:.png,properties:[:])!
 }
 nonisolated func col(_ c:[Int])->CGColor{CGColor(srgbRed:CGFloat(c[0])/255,green:CGFloat(c[1])/255,blue:CGFloat(c[2])/255,alpha:1)}
 nonisolated func rect(_ ctx:CGContext,_ x:Int,_ y:Int,_ w:Int,_ h:Int,_ r:Int,_ c:[Int]){
 ctx.setFillColor(col(c));ctx.addPath(CGPath(roundedRect:CGRect(x:x,y:y,width:w,height:h),cornerWidth:CGFloat(r),cornerHeight:CGFloat(r),transform:nil));ctx.fillPath()
 }
 let purple=[96,64,227], white=[255,255,255],black=[30,24,56],mint=[160,249,212]
 let path=URL(fileURLWithPath:FileManager.default.currentDirectoryPath)
 let set=path.child("build/LayerPort.iconset")
 try FileManager.default.createDirectory(at:set,withIntermediateDirectories:true)
 for a in [16,32,128,256,512]{for k in 1...2{
 let w=a*k
 let output=draw(w,w){g in
 g.scaleBy(x:CGFloat(w)/1024,y:CGFloat(w)/1024)
 rect(g,84,84,856,856,194,purple)
 for i in [2,1,0]{
 let base=196+i*141
 g.move(to:CGPoint(x:512,y:base));g.addLine(to:CGPoint(x:798,y:base+158));g.addLine(to:CGPoint(x:512,y:base+316));g.addLine(to:CGPoint(x:226,y:base+158));g.closePath()
 g.setLineWidth(45);g.setLineJoin(.round);g.setStrokeColor(col(purple));g.setFillColor(col([white,mint,[38,24,120]][i]));g.drawPath(using:.fillStroke)
 }
 }
 try output.write(to:set.child("icon_\(a)x\(a)"+(k==1 ? "":"@2x")+".png"))
 }}
 var nodes=[Obj]()
 let demo=draw(720,420){g in
 func shape(_ name:String,_ x:Int,_ y:Int,_ w:Int,_ h:Int,_ r:Int,_ c:[Int],_ circle:Bool=false){
 nodes.append(["kind":circle ? "ellipse":"rect","alpha":1,"name":name,"x":x,"y":y,"w":w,"h":h,"radius":r,"fill":c+[1]])
 if circle{g.setFillColor(col(c));g.fillEllipse(in:CGRect(x:x,y:y,width:w,height:h))}else{rect(g,x,y,w,h,r,c)}
 }
 func label(_ str:String,_ x:Int,_ y:Int,_ pt:Int,_ c:[Int]){
 let font=CTFontCreateWithName("HelveticaNeue-Bold" as CFString,CGFloat(pt),nil)
 let s=NSAttributedString(string:str,attributes:[NSAttributedString.Key(kCTFontAttributeName as String):font,NSAttributedString.Key(kCTForegroundColorAttributeName as String):col(c)])
 g.saveGState();g.translateBy(x:CGFloat(x),y:CGFloat(y));g.scaleBy(x:1,y:-1);g.textPosition=CGPoint.zero;CTLineDraw(CTLineCreateWithAttributedString(s),g);g.restoreGState()
 let run:Obj=["start":0,"end":str.count,"family":"Helvetica Neue","style":"Bold","fill":c+[1],"size":pt,"leading":Double(pt)*1.2,"tracking":0]
 nodes.append(["name":str,"kind":"text","value":str,"x":x,"y":y-pt,"w":450,"h":pt+4,"runs":[run],"rows":[["x":0,"y":pt,"value":str]],"alpha":1])
 }
 shape("Paper",0,0,720,420,0,black)
 shape("Panel",490,28,202,364,100,purple)
 shape("Disc",507,46,168,168,0,mint,true)
 shape("Dot",559,98,64,64,0,black,true)
 shape("Accent",38,40,32,10,5,mint)
 label("STUDIO   /   01",84,52,18,mint)
 label("Layer",32,205,108,white)
 label("Port.",32,307,108,white)
 label("EDITABLE   BY   DESIGN",40,382,17,mint)
 }
 let group:Obj=["kind":"group","name":"Layout","x":0,"y":0,"w":720,"h":420,"alpha":1,"kids":nodes]
 let d:Obj=["version":1,"source":"figma","w":720,"h":420,"name":"LayerPort · Demo","kids":[group],"notes":[],"ref":demo.base64EncodedString()]
 try JSONSerialization.data(withJSONObject:d).write(to:path.child("resources/Demo.layerport"))
 try demo.write(to:path.child("build/demo.png"))
 let j=try prepare(try loadDoc(path.child("resources/Demo.layerport")),dir:path.child("build/Check-"+UUID().uuidString.prefix(6)),template:path.child("resources/bridge.jsx"))
 print(j.script.path,j.command)
 let reverse=try prepare(nil,dir:path.child("build/Rev-"+UUID().uuidString.prefix(6)),template:path.child("resources/bridge.jsx"))
 print(reverse.script.path)
 let other=draw(720,420){g in rect(g,0,0,720,420,0,white)}
 try other.write(to:path.child("build/other.png"))
 let a=try compare(j.dir.child("source.png"),path.child("build/demo.png")),b=try compare(j.dir.child("source.png"),path.child("build/other.png"))
 print(a.score,b.score)
 assert(a.score.contains(" 0 /") && !b.score.contains(" 0 /"))
 }
}
