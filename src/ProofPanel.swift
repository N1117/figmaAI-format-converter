import SwiftUI
import UniformTypeIdentifiers
struct ProofPanel:View{
 @State private var message="请使用相同画板范围、分辨率和背景，两张 PNG 的长宽必须一致。"
 @State private var error=false
 @State private var proofs=[NSImage]()
 @State private var focus=0
 @State private var score=""
 func proof(){
  let p=NSOpenPanel();p.allowedContentTypes=[.png];p.message="选择 Figma 导出的原稿 PNG";p.prompt="选择原稿"
  guard p.runModal() == .OK,let a=p.url else{return}
  p.message="选择 Illustrator 按画板导出的同尺寸 PNG";p.prompt="选择结果"
  guard p.runModal() == .OK,let b=p.url else{return}
  do{
   let diff=try compare(a,b)
   guard let x=NSImage(contentsOf:a),let y=NSImage(contentsOf:b)else{throw Issue("无法加载图像。")}
   proofs=[x,y,diff.image];focus=2;score=diff.score;error=false
  }catch let e{error=true;message=e.localizedDescription}
 }
 var body:some View{
  VStack(alignment:.leading,spacing:12){
   if proofs.count==3{
    Image(nsImage:proofs[focus]).resizable().scaledToFit().frame(maxWidth:.infinity,maxHeight:.infinity).background(pale.opacity(0.4))
    HStack{
     Picker("",selection:$focus){Text("原稿").tag(0);Text("结果").tag(1);Text("差异").tag(2)}.labelsHidden().pickerStyle(.segmented).frame(width:198)
     Spacer();Text(score).font(.system(size:12));Spacer();Button("返回"){proofs=[]}.buttonStyle(LPButton())
    }
   }else{
    Spacer()
    VStack(spacing:16){
     Image(systemName:"rectangle.on.rectangle.angled").font(.system(size:44,weight:.light)).foregroundColor(accent)
     Text("对比 Figma 原稿与 AI 校样").font(.system(size:20,weight:.semibold))
     Text(message).foregroundColor(error ? .orange:.secondary).font(.system(size:13))
     Button("选择两张 PNG"){proof()}.buttonStyle(LPButton(primary:true))
    }.frame(maxWidth:.infinity)
    Spacer()
   }
  }
 }
}
