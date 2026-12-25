import SwiftUI

struct BriefEditor:View {
 @ObservedObject var m:StateModel
 @State private var saved=""
 private func field(_ key:String,_ hint:String,_ value:Binding<String>)->some View{
  HStack(spacing:10){
   Text(key).foregroundStyle(.secondary).frame(width:88,alignment:.leading)
   TextField(hint,text:value).textFieldStyle(.roundedBorder).accessibilityLabel(key)
  }
 }
 var body:some View{
  VStack(alignment:.leading,spacing:16){
   HStack{
    VStack(alignment:.leading,spacing:4){
     Text("制作说明").font(.system(size:22,weight:.bold))
     Text("自动保存上次填写的参数。成品和出血跟随当前画稿。").font(.system(size:12)).foregroundColor(.secondary)
    }
    Spacer()
    Menu("套用模板"){
     Button("新建空白模板"){m.briefs.title="";m.briefs.last=PrintBrief();saved=""}
     if !m.briefs.presets.isEmpty{Divider()}
     ForEach(m.briefs.presets.keys.sorted(),id:\.self){key in Button(key){m.briefs.select(key);saved="已套用"}}
    }.frame(width:115)
   }
   HStack{
    TextField("模板名称，例如 A4 单页",text:$m.briefs.title).textFieldStyle(.roundedBorder).accessibilityLabel("模板名称")
    Button(m.briefs.presets[m.briefs.title] == nil ? "保存为模板":"更新模板"){
     m.briefs.save();saved="已保存"
    }.disabled(m.briefs.title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
    if !saved.isEmpty{Text(saved).foregroundStyle(.teal).font(.system(size:12))}
   }
   Divider()
   HStack(alignment:.top,spacing:20){
    VStack(alignment:.leading,spacing:12){
     field("纸张 / 材料","例如 哑粉纸、合成纸",$m.briefs.last.paper)
     field("克重 / 厚度","例如 250 g/m²",$m.briefs.last.weight)
     field("印刷方式","例如 数码、胶印、UV",$m.briefs.last.method)
     field("印刷面数","例如 单面、双面",$m.briefs.last.sides)
     field("后道工艺","例如 覆哑膜、局部 UV",$m.briefs.last.finish)
     field("制作数量","填写数字与单位",$m.briefs.last.qty)
     Text("备注 / 打样要求").foregroundStyle(.secondary)
     TextEditor(text:$m.briefs.last.notes).font(.system(size:13)).padding(6).frame(height:97).overlay(RoundedRectangle(cornerRadius:6).stroke(Color.gray.opacity(0.32))).accessibilityLabel("备注")
    }.frame(width:329)
    VStack(alignment:.leading,spacing:10){
     Label("供应商预览",systemImage:"doc.text").font(.system(size:12,weight:.semibold)).foregroundColor(accent)
     ScrollView{Text(m.spec).font(.system(size:12)).frame(maxWidth:.infinity,alignment:.leading).lineSpacing(4).textSelection(.enabled)}
    }.padding(15).frame(maxWidth:.infinity,maxHeight:.infinity).background(pale.opacity(0.68),in:RoundedRectangle(cornerRadius:12))
   }
   Divider()
   HStack{
    Text("空白项显示为「待确认」").font(.system(size:12)).foregroundColor(.secondary)
    Spacer()
    Button("关闭"){m.editingBrief=false}.buttonStyle(.plain)
    Button(m.copied ? "已复制":"复制说明"){m.copySpec()}.buttonStyle(LPButton())
    Button("随 AI 打包"){m.includeBrief=true;m.editingBrief=false}.buttonStyle(LPButton(primary:true))
   }
  }.padding(24).frame(width:780,height:603).preferredColorScheme(.light)
   .onChange(of:m.briefs.last){_ in saved="";m.changed()}
   .onChange(of:m.briefs.title){_ in saved=""}
 }
}
