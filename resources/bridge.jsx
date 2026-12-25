// LayerPort / Illustrator ExtendScript. Does not change or close the source document.
(function(){
 var base=File($.fileName).parent;
 var setup=/*CONFIG*/null;
 if(!setup)throw Error("Missing LayerPort configuration");
 var notes=[],W=setup.w,H=setup.h,old=app.userInteractionLevel,cs=app.coordinateSystem;
 var plan=setup.printPlan,scale=plan?plan.scale:1,bleed=plan?plan.bleed:0,proofScale=setup.source==='figma'?Math.min(1,4096/Math.max(W,H))/scale:1;
 var importedText=0,clipCount=0,joined=0,verified=0;
 // All Figma geometry, including global crop paths, uses the same outer origin.
 function scaleBox(z){
  var names=['x','y','w','h','radius','weight'],i,k;
  for(i=0;i<names.length;i++){k=names[i];if(typeof z[k]==='number')z[k]*=scale}
 }
 function scaleNode(z){
  var i;
  scaleBox(z);
  if(z.clip)scaleBox(z.clip);
  if(z.kids)for(i=0;i<z.kids.length;i++)scaleNode(z.kids[i]);
  if(z.rows)for(i=0;i<z.rows.length;i++)scaleBox(z.rows[i]);
  if(z.runs)for(i=0;i<z.runs.length;i++){z.runs[i].size*=scale;z.runs[i].leading*=scale}
 }
 function file(n){return new File(base.fullName+'/'+n)}
 function write(f,v){f.encoding='UTF-8';if(!f.open('w'))throw Error('无法写入 '+f.name);if(!f.write(v)){f.close();throw Error('写入失败')}f.close()}
 function json(o){
  if(o===null||typeof o==='undefined')return 'null';
  if(typeof o==='string')return '"'+o.replace(/["\\\x00-\x1f\u2028\u2029]/g,function(c){return '\\u'+('000'+c.charCodeAt(0).toString(16)).slice(-4)})+'"';
  if(typeof o==='number')return isFinite(o)?String(o):'null';
  if(typeof o==='boolean')return String(o);
  var i,s=[];
  if(o instanceof Array){for(i=0;i<o.length;i++)s.push(json(o[i]));return '['+s.join(',')+']'}
  for(i in o)if(o.hasOwnProperty(i))s.push(json(i)+':'+json(o[i]));return '{'+s.join(',')+'}';
 }
 function data64(f){
  f.encoding='BINARY';if(!f.open('r'))throw Error('PNG 读取失败');var str=f.read();f.close();
  var table='ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/',out=[],chunk='',i,b;
  for(i=0;i<str.length;i+=3){
   b=(str.charCodeAt(i)<<16)|(str.charCodeAt(i+1)<<8)|str.charCodeAt(i+2);
   chunk+=table.charAt(b>>18)+table.charAt((b>>12)&63)+(i+1<str.length?table.charAt((b>>6)&63):'=')+(i+2<str.length?table.charAt(b&63):'=');
   if(chunk.length>=8192){out.push(chunk);chunk=''}
  }
  out.push(chunk);return out.join('');
 }
 function png(doc,r,filename,k){
  var p=new ImageCaptureOptions();p.antiAliasing=true;p.transparency=true;p.matte=false;
  p.resolution=Math.max(1,72*k);
  var f=file(filename);doc.imageCapture(f,r,p);if(!f.exists)throw Error('无法输出校样');return f;
 }
 function col(c){var p=new RGBColor();p.red=c[0];p.green=c[1];p.blue=c[2];return p}
 var fonts={},miss={},typefaces={};
 function key(k){return String(k).toLowerCase().replace(/[\s_-]/g,'')}
 function findFont(r){
  var k=key(r.family+r.style),i,f,partial=null;
  if(fonts[k])return fonts[k];
  for(i=0;i<app.textFonts.length;i++){
   f=app.textFonts[i];
   if(key(f.family+f.style)===k||key(f.name)===k)return fonts[k]=f;
   if(!partial&&key(f.family)===key(r.family))partial=f;
  }
  if(!miss[k]){notes.push('字体替换 · '+r.family+' '+r.style);miss[k]=true}
  return fonts[k]=partial||app.textFonts[0];
 }
 function style(a,r){
  var font=findFont(r);
  typefaces[font.name]={family:String(font.family),style:String(font.style),name:String(font.name)};
  a.textFont=font;a.size=r.size;a.fillColor=col(r.fill);
  a.autoLeading=false;a.leading=r.leading;a.tracking=Math.round(r.tracking||0);
 }
 var dst,L,T,skipped=[],nativeCount=0,svgCount=0;
 function label(z){return String(z.name||z.kind).slice(0,128)}
 function textLine(parent,z,value,x,y,row){
  var rr=z.runs,off=row&&row.start!=null?row.start:0,i,j,r,first=0;
  while(first+1<rr.length&&rr[first].end<=off)first++;
  var tf=parent.textFrames.pointText([L+x,T-y]);
  tf.contents=value.replace(/\n/g,'\r');tf.name=String(value).slice(0,96);
  style(tf.textRange.characterAttributes,rr[first]);
  for(i=first+1;i<rr.length;i++){
   r=rr[i];if(r.start>=off+value.length)break;
   for(j=Math.max(r.start-off,0);j<Math.min(r.end-off,tf.characters.length);j++)style(tf.characters[j].characterAttributes,r);
  }
  if(z.samples){
   for(j=0;j<tf.characters.length;j++)if(z.samples[String(j+off)])tf.characters[j].characterAttributes.fillColor=col(z.samples[String(j+off)]);
  }
  if(z.stroke&&z.weight){tf.textRange.characterAttributes.strokeColor=col(z.stroke);tf.textRange.characterAttributes.strokeWeight=z.weight}
  if(row&&row.leading){
   tf.textRange.characterAttributes.autoLeading=false;
   tf.textRange.characterAttributes.leading=row.leading;
   tf.textRange.paragraphAttributes.spaceBefore=0;tf.textRange.paragraphAttributes.spaceAfter=0;
  }
  if(!row){
   if(z.align==='CENTER')tf.paragraphs[0].paragraphAttributes.justification=Justification.CENTER;
   if(z.align==='RIGHT')tf.paragraphs[0].paragraphAttributes.justification=Justification.RIGHT;
   tf.left=L+z.x;tf.top=T-z.y;
  }
  tf.opacity=100*z.alpha*(rr[first].fill.length>3?rr[first].fill[3]:1);
  return tf;
 }
 // A single multiline live type object when style, line start and leading agree.
 function paragraph(z){
  var a=z.rows,i,step,lines=[];
  if(!a||a.length<2||z.runs.length!==1||z.samples)return false;
  step=(a[a.length-1].y-a[0].y)/(a.length-1);
  if(!(step>0))return false;
  for(i=0;i<a.length;i++){
   if(Math.abs(a[i].x-a[0].x)>0.45*scale||Math.abs(a[i].y-a[0].y-i*step)>0.35*scale)return false;
   lines.push(a[i].value.replace(/[ \t]+$/g,''));
  }
  return {value:lines.join('\r'),x:a[0].x,y:a[0].y,start:a[0].start||0,leading:step};
 }
 function makeClip(g,c){
  var left=L+c.x,top=T-c.y,w=c.w,h=c.h,rad=Math.max(0,Math.min(w/2,h/2,c.radius||0)),p;
  if(c.ellipse)p=g.pathItems.ellipse(top,left,w,h);
  else if(rad>0)p=g.pathItems.roundedRectangle(top,left,w,h,rad,rad);
  else p=g.pathItems.rectangle(top,left,w,h);
  p.name='LayerPort · 裁切边界';p.filled=false;p.stroked=false;
  p.zOrder(ZOrderMethod.BRINGTOFRONT);p.clipping=true;g.clipped=true;clipCount++;
 }
 function bounds(p,z,x,y){
  var v=p.visibleBounds;
  if(v[2]>v[0]&&v[1]>v[3]&&z.w>0&&z.h>0){
   var sx=z.w/(v[2]-v[0])*100,sy=z.h/(v[1]-v[3])*100;
   if(Math.abs(sx-100)>.02||Math.abs(sy-100)>.02)p.resize(sx,sy,true,true,true,true,(sx+sy)/2);
  }
  v=p.visibleBounds;p.translate(x-v[0],y-v[1]);
 }
 function nativePath(parent,z,x,y){
  var d=z.native,parts=d.parts,multi=parts.length>1,root=multi?parent.compoundPathItems.add():parent.pathItems.add();
  try{
   var i,j,part,k,pp,a,pts,obj;
   for(i=0;i<parts.length;i++){
    part=parts[i];a=multi?root.pathItems.add():root;pts=[];
    for(j=0;j<part.knots.length;j++){k=part.knots[j];pts.push([x+k[0]*scale,y-k[1]*scale])}
    a.setEntirePath(pts);a.closed=part.closed;
    for(j=0;j<part.knots.length;j++){
     k=part.knots[j];pp=a.pathPoints[j];
     if(k[2]!==k[0]||k[3]!==k[1])pp.leftDirection=[x+k[2]*scale,y-k[3]*scale];
     if(k[4]!==k[0]||k[5]!==k[1])pp.rightDirection=[x+k[4]*scale,y-k[5]*scale];
    }
   }
   obj=multi?root.pathItems[0]:root;
   obj.evenodd=!!d.even;obj.filled=!!d.fill;if(d.fill)obj.fillColor=col(d.fill);
   obj.stroked=!!d.stroke;
   if(d.stroke){
    obj.strokeColor=col(d.stroke);obj.strokeWidth=d.width*scale;
    obj.strokeCap=d.cap==='round'?StrokeCap.ROUNDENDCAP:d.cap==='square'?StrokeCap.PROJECTINGENDCAP:StrokeCap.BUTTENDCAP;
    obj.strokeJoin=d.join==='round'?StrokeJoin.ROUNDENDJOIN:d.join==='bevel'?StrokeJoin.BEVELENDJOIN:StrokeJoin.MITERENDJOIN;
   }
   bounds(root,z,x,y);
   root.opacity=100*z.alpha*d.opacity;root.name=label(z);
   nativeCount++;
  }catch(problem){try{root.remove()}catch(ignore){}throw problem}
 }
 function vector(parent,z,x,y){
  if(z.native){
   try{nativePath(parent,z,x,y);return}
   catch(e){notes.push(label(z)+' · 路径重建异常，改用本地 SVG 导入 '+e)}
  }
  var p=null;
  try{
   p=dst.groupItems.createFromFile(file(z.asset));
   p.move(parent,ElementPlacement.PLACEATBEGINNING);
   bounds(p,z,x,y);p.name=label(z);p.opacity=z.alpha*100;svgCount++;
  }catch(err){
   if(p)try{p.remove()}catch(_){}
   if(!z.fallbackAsset)throw err;
   notes.push(label(z)+' · SVG 无法导入，使用透明备用图');
   put(parent,{kind:'bitmap',asset:z.fallbackAsset,w:z.w,h:z.h,x:z.x,y:z.y,name:z.name,alpha:z.alpha});
  }
 }
 function safePut(parent,z){
  try{put(parent,z)}
  catch(err){
   skipped.push(label(z)+' · '+String(err)+' ('+err.line+')');
   try{dst.activate();dst.selection=null}catch(_){}
  }
 }
 function put(parent,z){
  var p,i,r,q,g,items,pen,x=L+z.x,y=T-z.y;
  if(z.kind==='group'){
   p=parent.groupItems.add();for(i=0;i<z.kids.length;i++)safePut(p,z.kids[i]);
   if(z.clip)makeClip(p,z.clip);
  }else if(z.kind==='text'){
   var block=paragraph(z);
   if(block){
    textLine(parent,z,block.value,z.x+block.x,z.y+block.y,block);joined++;
   }else if(z.rows&&z.rows.length){
    g=z.rows.length>1?parent.groupItems.add():parent;
    for(i=0;i<z.rows.length;i++){r=z.rows[i];if(r.value)textLine(g,z,r.value,z.x+r.x,z.y+r.y,r)}
    if(g!==parent)g.name=label(z);
   }else textLine(parent,z,z.value,z.x,z.y,false);
   if(z.value.replace(/\s/g,''))importedText++;
   return;
  }else if(z.kind==='bitmap'){
   p=dst.placedItems.add();p.file=file(z.asset);p.move(parent,ElementPlacement.PLACEATBEGINNING);
   p.width=z.w;p.height=z.h;p.position=[x,y];p.name=label(z);p.opacity=z.alpha*100;p.embed();return;
  }else if(z.kind==='svg'){
   vector(parent,z,x,y);return;
  }else{
   pen=z.stroke?z.weight:0;
   var off=(z.align==='INSIDE'?1:z.align==='OUTSIDE'?-1:0)*pen/2;
   var w=Math.max(.01,z.w-2*off),h=Math.max(.01,z.h-2*off);
   x+=off;y-=off;
   var rad=Math.max(0,Math.min(w/2,h/2,(z.radius||0)-off));
   if(z.kind==='ellipse')p=parent.pathItems.ellipse(y,x,w,h);
   else if(rad>0&&z.radius)p=parent.pathItems.roundedRectangle(y,x,w,h,rad,rad);
   else p=parent.pathItems.rectangle(y,x,w,h);
   p.filled=!!z.fill;if(z.fill)p.fillColor=col(z.fill);
   p.stroked=!!z.stroke;if(z.stroke){p.strokeWidth=pen;p.strokeColor=col(z.stroke)}
   if(z.fill&&z.stroke&&z.fill[3]!==z.stroke[3])notes.push(z.name+' · 填充和描边透明度不同');
   var c=z.fill||z.stroke;if(c&&c.length>3)z.alpha*=c[3];
  }
  p.name=label(z);p.opacity=100*z.alpha;
 }
 function checkType(){
  var list=[],i,tf,copy,value;
  for(i=0;i<dst.textFrames.length;i++)list.push(dst.textFrames[i]);
  for(i=0;i<list.length;i++){
   tf=list[i];value=tf.contents;copy=null;
   if(!tf.editable||tf.locked||tf.hidden||!value)throw Error('文字不可编辑 · '+tf.name);
   // Probe a disposable duplicate within the NEW document. Never edit a source layer.
   try{
    copy=tf.duplicate();copy.contents='LP-test';
    if(copy.contents!=='LP-test'||tf.contents!==value)throw Error('文字试改失败 · '+tf.name);
    verified++;
   }finally{if(copy)copy.remove()}
  }
  if(list.length!==dst.textFrames.length)throw Error('文本框数量变化');
 }
 function importDoc(){
  var target=setup.saveURL?new File(setup.saveURL):file('Illustrator.ai');if(target.exists||file("Partial.ai").exists)throw Error('目标 AI 已存在，请从 Mac 应用重新生成任务。');
  if(plan){
   // Illustrator 29 can silently ignore DocumentPreset.documentBleedOffsetRect.
   // Open a job-local copy of a verified empty RGB document with native 3 mm bleed.
   var blank=file('Assets/Bleed3.ai');
   if(!blank.exists)throw Error('缺少 3 mm 出血模板，请用新版 LayerPort 重新生成任务');
   var prior=app.documents.length;
   dst=app.open(blank);
   if(app.documents.length<=prior||dst.pageItems.length||dst.artboards.length!==1||dst.layers.length!==1||dst.documentColorSpace!==DocumentColorSpace.RGB)throw Error('需要未打开的空白 RGB 模板');
   var q=dst.artboards[0].artboardRect,cx=(q[0]+q[2])/2,cy=(q[1]+q[3])/2;
   dst.artboards[0].artboardRect=[cx-plan.width/2,cy+plan.height/2,cx+plan.width/2,cy-plan.height/2];
   W*=scale;H*=scale;
   for(var k=0;k<setup.kids.length;k++)scaleNode(setup.kids[k]);
  }else dst=app.documents.add(DocumentColorSpace.RGB,W,H);
  var board=dst.artboards[0].artboardRect;L=board[0]-bleed;T=board[1]+bleed;
  var proofRect=[L,T,L+W,T-H];
  if(plan){
   if(Math.abs(board[2]-board[0]-plan.width)>.01||Math.abs(board[1]-board[3]-plan.height)>.01)throw Error('印刷画板实际尺寸不符');
   dst.artboards[0].name=String(setup.name||'Artboard').slice(0,80)+' · 3 mm';
   notes.push('画板 '+((board[2]-board[0])*25.4/72).toFixed(2)+' × '+((board[1]-board[3])*25.4/72).toFixed(2)+' mm · 含出血 '+(W*25.4/72).toFixed(2)+' × '+(H*25.4/72).toFixed(2)+' mm');
  }
  var layer=dst.layers[0];layer.name='Editable · 可编辑';
  for(var i=0;i<setup.kids.length;i++){
   var top=setup.kids[i];
   if(plan&&top.kind==='group'&&!top.clip&&Math.abs(top.x)<.01&&Math.abs(top.y)<.01&&Math.abs(top.w-W)<.01&&Math.abs(top.h-H)<.01)
    top.clip={x:0,y:0,w:W,h:H,radius:0};
   safePut(layer,top);
  }
  dst.selection=null;
  try{checkType()}catch(e){skipped.push('文字校验 · '+e+' ('+e.line+')')}
  if(typeof setup.liveText==='number'&&importedText!==setup.liveText)skipped.push('输入文字层未全部生成');
  notes.push('文字图层 '+importedText+' / '+(typeof setup.sourceText==='number'?setup.sourceText:'未知')+' · 多行文本 '+joined+' · 裁切组 '+clipCount);
  notes.push('副本试改通过 '+verified+' / '+dst.textFrames.length+' 个文本框');
  write(file('fonts.json'),json(typefaces));
  if(setup.outline&&!skipped.length){
   var originalCount=dst.textFrames.length;
   for(var t=originalCount-1;t>=0;t--){
    var editable=dst.textFrames[t],name=editable.name;
    var curve=editable.createOutline();curve.name=name;
   }
   if(dst.textFrames.length)throw Error('仍有文字未转曲，已停止交付。');
   dst.selection=null;layer.name='Outlined · 文字已转曲';
   notes.push('已转曲 '+originalCount+' 个文本框，剩余原生文字 0');
  }
  if(setup.ref&&!setup.outline){
   var ref=dst.layers.add();ref.name='Reference · 原稿对照';
   put(ref,{kind:'bitmap',asset:'source.png',w:W,h:H,x:0,y:0,name:'Figma',alpha:1});
   dst.selection=null;dst.activeLayer=layer;ref.visible=false;ref.locked=true;
  }
  var opt=new IllustratorSaveOptions();opt.pdfCompatible=true;opt.embedLinkedFiles=true;
  if(dst.placedItems.length!==0)skipped.push('尚有外部链接，未生成交付版');
  notes.push('外部链接 '+dst.placedItems.length+' · 图片已嵌入');
  notes.push('原生矢量 '+nativeCount+' · SVG 组 '+svgCount);
  if(skipped.length){
   target=file('Partial.ai');notes.push('⚠ 未完整转换：'+skipped.join(' / '));
  }
  dst.saveAs(target,opt);
  if(!target.exists)throw Error('AI 未写入');
  try{png(dst,proofRect,'result.png',proofScale)}catch(e){notes.push(String(e))}
  notes.push('AI 文本框 '+dst.textFrames.length+' · 路径 '+dst.pathItems.length+' · 位图（含对照层） '+dst.rasterItems.length);
  if(skipped.length)throw Error('有 '+skipped.length+' 个对象未生成，已将其它图层保存为 Partial.ai，请查看转换记录');
 }
 function rgb(c){
  if(!c||c.typename==='NoColor')return null;
  if(c.typename==='RGBColor')return [c.red,c.green,c.blue];
  if(c.typename==='CMYKColor')return app.convertSampleColor(ImageColorSpace.CMYK,[c.cyan,c.magenta,c.yellow,c.black],ImageColorSpace.RGB,ColorConvertPurpose.defaultpurpose);
  if(c.typename==='GrayColor'){var v=(100-c.gray)*2.55;return [v,v,v]}
  throw Error('复杂色彩');
 }
 var src,serial=0,backScale=1;
 function raster(a,z){
  var b=a.visibleBounds,w=b[2]-b[0],h=b[1]-b[3];
  if(!(w>0&&h>0))return null;
  var tmp=app.documents.add(DocumentColorSpace.RGB,Math.max(1,w),Math.max(1,h));
  try{
   var r=tmp.artboards[0].artboardRect;
   var copy=a.duplicate(tmp.layers[0],ElementPlacement.PLACEATBEGINNING);
   copy.locked=false;
   var v=copy.visibleBounds;copy.translate(r[0]-v[0],r[1]-v[1]);
   var f=png(tmp,[r[0],r[1],r[0]+w,r[1]-h],'part'+(++serial)+'.png',Math.min(Math.max(2,backScale),4096/Math.max(w,h)));
   z.kind='bitmap';z.x=b[0]-L;z.y=T-b[1];z.w=w;z.h=h;z.alpha=1;z.data=data64(f);
   notes.push(z.name+' · 外观保留为局部位图');return z;
  }finally{tmp.close(SaveOptions.DONOTSAVECHANGES);src.activate()}
 }
 function pathStr(a,x,y){
  var pt=a.pathPoints;
  if(!pt.length)return '';
  function xy(b){return (b[0]-x)*backScale+' '+(y-b[1])*backScale}
  var v='M '+xy(pt[0].anchor);
  for(var i=1;i<pt.length+(a.closed?1:0);i++){
   var pre=pt[i-1],p=pt[i%pt.length];
   if(xy(pre.rightDirection)===xy(pre.anchor)&&xy(p.leftDirection)===xy(p.anchor))v+=' L '+xy(p.anchor);
   else v+=' C '+xy(pre.rightDirection)+' '+xy(p.leftDirection)+' '+xy(p.anchor);
  }
  return v+(a.closed?' Z ':' ');
 }
 function clipInfo(group){
  for(var i=0;i<group.pathItems.length;i++){
   var p=group.pathItems[i];
   if(!p.clipping||p.parent!==group||p.name!=='LayerPort · 裁切边界')continue;
   var b=p.geometricBounds,w=b[2]-b[0],h=b[1]-b[3],r=0;
   if(p.pathPoints.length===8){
    r=Math.min(w,h)/2;
    for(var j=0;j<8;j++){
     var pt=p.pathPoints[j].anchor;
     if(Math.abs(pt[1]-b[1])<.01)r=Math.min(r,Math.abs(pt[0]-b[0]),Math.abs(b[2]-pt[0]));
    }
   }
   return {x:b[0]-L,y:T-b[1],w:w,h:h,radius:r};
  }
  return null;
 }
 function readItem(a){
  if(a.hidden||a.opacity===0||a.guides)return null;
  var b=a.geometricBounds,i,p,z={name:a.name||a.typename,x:b[0]-L,y:T-b[1],w:b[2]-b[0],h:b[1]-b[3],alpha:a.opacity/100};
  if(a.blendingMode!==BlendModes.NORMAL)notes.push(z.name+' · 混合模式需校对');
  if(a.typename==='GroupItem'){
   var info=a.clipped?clipInfo(a):null;
   if(!a.clipped||info){
    if(info)z.clip=info;
    z.kind='group';z.kids=walk(a);return z.kids.length?z:null;
   }
  }
  try{
   if(a.typename==='TextFrame'&&a.kind!==TextType.PATHTEXT&&Math.abs(a.matrix.mValueB)<.00001&&Math.abs(a.matrix.mValueC)<.00001&&a.matrix.mValueA>0){
    z.kind='text';z.value='';z.runs=[];z.area=a.kind===TextType.AREATEXT;
    var just=a.paragraphs[0].paragraphAttributes.justification;
    z.align=just===Justification.CENTER?'CENTER':just===Justification.RIGHT?'RIGHT':'LEFT';
    var prior='',run;
    for(i=0;i<a.characters.length;i++){
     var ch=a.characters[i],ca=ch.characterAttributes,ft=ca.textFont;
     var c=rgb(ca.fillColor);if(!c)throw Error('描边文字');
     var id=[ft.name,ca.size,ca.tracking,c.join(','),ca.leading].join('/');
     if(id!==prior){run={start:z.value.length,family:ft.family,style:ft.style,size:ca.size,fill:c,leading:ca.autoLeading?ca.size*1.2:ca.leading,tracking:ca.tracking||0};z.runs.push(run);prior=id}
     z.value+=ch.contents.replace(/[\r\u0003]/g,'\n');run.end=z.value.length;
    }
    if(z.value){notes.push(z.name+' · 请检查基线与换行');return z}return null;
   }
   if(a.typename==='PathItem'||a.typename==='CompoundPathItem'){
    z.kind='path';p=a.typename==='PathItem'?a:a.pathItems[0];
    z.even=p.evenodd;z.fill=p.filled?rgb(p.fillColor):null;z.stroke=p.stroked?rgb(p.strokeColor):null;
    if(!z.fill&&!z.stroke)return null;
    if(p.stroked){
     z.weight=p.strokeWidth;z.cap=p.strokeCap===StrokeCap.ROUNDENDCAP?'ROUND':p.strokeCap===StrokeCap.PROJECTINGENDCAP?'SQUARE':'NONE';
     z.join=p.strokeJoin===StrokeJoin.ROUNDENDJOIN?'ROUND':p.strokeJoin===StrokeJoin.BEVELENDJOIN?'BEVEL':'MITER';
     var dd=p.strokeDashes;if(dd&&dd.length){z.dash=[];for(i=0;i<dd.length;i++)z.dash.push(dd[i])}
    }
    z.path='';if(a===p)z.path=pathStr(a,b[0],b[1]);
    else for(i=0;i<a.pathItems.length;i++)z.path+=pathStr(a.pathItems[i],b[0],b[1]);
    return z.path?z:null;
   }
  }catch(e){notes.push(z.name+' · '+String(e))}
  return raster(a,z);
 }
 function walk(parent){
  var list=[],items=parent.pageItems,i,v,a,b;
  for(i=items.length-1;i>=0;i--){
   a=items[i];if(a.parent!==parent||a.hidden||(a.typename==='PathItem'&&a.clipping))continue;
   b=a.visibleBounds;if(b[2]<L||b[0]>L+W||b[1]<T-H||b[3]>T)continue;
   v=readItem(a);if(v)list.push(v);
  }
  if(parent.typename==='Layer')for(i=parent.layers.length-1;i>=0;i--){v=readLayer(parent.layers[i]);if(v)list.push(v)}
  return list;
 }
 function readLayer(layer){
  if(!layer.visible)return null;
  var kids=walk(layer);return kids.length?{kind:'group',name:layer.name,alpha:layer.opacity/100,kids:kids}:null;
 }
 function cleanSize(x){return Math.abs(x-Math.round(x))<.01?Math.round(x):x}
 function exportDoc(){
  if(!app.documents.length)throw Error('请在 Illustrator 打开文件并选中画板。');
  var reverseFile=setup.saveURL?new File(setup.saveURL):file('Figma.layerport');
  if(reverseFile.exists)throw Error('此任务已完成，请新建导出任务。');
  src=app.activeDocument;var board=src.artboards[src.artboards.getActiveArtboardIndex()],r=board.artboardRect;
  L=r[0];T=r[1];W=r[2]-L;H=T-r[3];
  // Restore the print scale for our own named print artboard and layer.
  if(/ · 3 mm$/.test(board.name)&&src.layers.length&&/^(Editable · 可编辑|Outlined · 文字已转曲)$/.test(src.layers[src.layers.length-1].name)){
   var extra=3*72/25.4;backScale=254/72;
   L-=extra;T+=extra;W+=2*extra;H+=2*extra;
   r=[L,T,L+W,T-H];
   notes.push('已还原含出血画框，10 px/mm，四边各 30 px');
  }
  if(Math.max(W,H)>16000)throw Error('请将画板控制在 16000 pt 内。');
  var d={source:'illustrator',version:1,name:board.name,w:W,h:H,kids:[],notes:notes};
  if(src.documentColorSpace===DocumentColorSpace.CMYK)notes.push('CMYK → RGB，请重新校色');
  d.ref=data64(png(src,r,'source.png',Math.min(backScale,4096/Math.max(W,H))));
  for(var i=src.layers.length-1;i>=0;i--){var l=readLayer(src.layers[i]);if(l)d.kids.push(l)}
  if(!d.kids.length)throw Error('画板上没有可见对象');
  if(backScale!==1){
   scale=backScale;
   d.w=cleanSize(W*scale);d.h=cleanSize(H*scale);
   if(Math.max(d.w,d.h)>16000)throw Error('含出血的 Figma 画框大于 16000 px');
   for(var ix=0;ix<d.kids.length;ix++)scaleNode(d.kids[ix]);
  }
  write(reverseFile,json(d));
 }
 var result='OK';
 try{
  app.userInteractionLevel=UserInteractionLevel.DONTDISPLAYALERTS;
  app.coordinateSystem=CoordinateSystem.DOCUMENTCOORDINATESYSTEM;
  if(setup.source==='figma')importDoc();else exportDoc();
 }catch(err){result='ERROR · '+err+' ('+err.line+')'}
 finally{app.userInteractionLevel=old;app.coordinateSystem=cs}
 write(file('report.txt'),[result].concat(setup.notes||[]).concat(notes).join('\n'));
 if(result!=='OK')alert('LayerPort\n'+result);
 return result;
})();
