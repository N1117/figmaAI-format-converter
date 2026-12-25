// LayerPort / Illustrator ExtendScript. Does not change or close the source document.
(function(){
 var base=File($.fileName).parent;
 var setup=/*CONFIG*/null;
 if(!setup)throw Error("Missing LayerPort configuration");
 var startedAt=new Date().getTime();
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
 var fontList=null,byName={},byFamily={};
 function findFont(r){
  var k='f'+key(r.family+r.style),i,f,all=app.textFonts,plain=r.family.replace(/\s/g,''),suffix=r.style.replace(/\s/g,'');
  if(fonts[k])return fonts[k];
  var candidates=[plain+'-'+suffix,plain+suffix];
  if(suffix==='Regular')candidates.push(plain,plain+'-Regular');
  for(i=0;i<candidates.length;i++)try{
   f=all.getByName(candidates[i]);
   if('f'+key(f.family+f.style)===k||'f'+key(f.name)===k)return fonts[k]=f;
  }catch(_){}
  // Resolve unusual PostScript names in a single table scan across all artboards.
  if(!fontList){
   fontList=all.length;
   for(i=0;i<fontList;i++){
    f=all[i];
    var family='f'+key(f.family),name='f'+key(f.name),styleKey=family+key(f.style);
    if(!byFamily[family])byFamily[family]=f;
    if(!byName[name])byName[name]=f;
    if(!byName[styleKey])byName[styleKey]=f;
   }
  }
  if(byName[k])return fonts[k]=byName[k];
  if(!miss[k]){notes.push('字体替换 · '+r.family+' '+r.style);miss[k]=true}
  return fonts[k]=byFamily['f'+key(r.family)]||all[0];
 }
 function style(a,r){
  var font=findFont(r);
  typefaces[font.name]={family:String(font.family),style:String(font.style),name:String(font.name)};
  a.textFont=font;a.size=r.size;a.fillColor=col(r.fill);
  a.autoLeading=false;a.leading=r.leading;a.tracking=Math.round(r.tracking||0);
 }
 var dst,L,T,skipped=[],nativeCount=0,svgCount=0;
 function label(z){return String(z.name||z.kind).slice(0,128)}
 function story(parent,z){
  var first=z.rows&&z.rows.length?z.rows[0]:null;
  var x=L+z.x+(first?first.x:0),y=T-z.y-(first?first.y:0);
  var value=String(z.value).replace(/\r\n|\n/g,'\r');
  if(first&&z.joined&&(z.align==='CENTER'||z.align==='RIGHT'))x=L+z.x+z.w*(z.align==='CENTER'?0.5:1);
  var tf=parent.textFrames.pointText([x,y]),rr=z.runs,i,r,range,at,end,j;
  tf.contents=value;tf.name=label(z);var n=tf.characters.length;
  style(tf.textRange.characterAttributes,rr[0]);
  // Illustrator versions differ in how non-BMP characters are counted.
  var compactChars=n!==value.length;
  function idx(pos){return compactChars?value.slice(0,pos).replace(/[\ud800-\udbff][\udc00-\udfff]/g,'_').length:pos}
  for(i=1;i<rr.length;i++){
   r=rr[i];at=idx(r.start);end=Math.min(n,idx(r.end));if(at>=end)continue;
   try{
    range=tf.textRange;range.start=at;range.end=end;
    if(range.length!==end-at)throw Error('range');
    style(range.characterAttributes,r);
   }catch(_){for(j=at;j<end;j++)style(tf.characters[j].characterAttributes,r)}
  }
  if(z.samples)for(j in z.samples)if(z.samples.hasOwnProperty(j)&&idx(+j)<n)tf.characters[idx(+j)].characterAttributes.fillColor=col(z.samples[j]);
  if(z.stroke&&z.weight){tf.textRange.characterAttributes.strokeColor=col(z.stroke);tf.textRange.characterAttributes.strokeWeight=z.weight}
  var pa=tf.textRange.paragraphAttributes;
  pa.spaceBefore=0;pa.spaceAfter=0;
  if(z.joined)joined++;
  if((!first||z.joined)&&(z.align==='CENTER'||z.align==='RIGHT')){
   pa.justification=z.align==='CENTER'?Justification.CENTER:Justification.RIGHT;
  }
  if(!first){tf.left=L+z.x;tf.top=T-z.y}
  tf.opacity=100*z.alpha*(rr[0].fill.length>3?rr[0].fill[3]:1);
  if(tf.contents.replace(/\s/g,'')!==value.replace(/\s/g,''))throw Error('文字内容不完整');
  return tf;
 }
 function makeClip(g,c){
  var left=L+c.x,top=T-c.y,w=c.w,h=c.h,rad=Math.max(0,Math.min(w/2,h/2,c.radius||0)),p;
  if(c.parts){
   var root=c.parts.length===1?g.pathItems.add():g.compoundPathItems.add();
   for(var i=0;i<c.parts.length;i++){
    var a=c.parts[i],path=c.parts.length===1?root:root.pathItems.add(),pts=[],j,k;
    for(j=0;j<a.length;j++){k=a[j];pts.push([L+k[0]*scale,T-k[1]*scale])}
    path.setEntirePath(pts);path.closed=true;
    for(j=0;j<a.length;j++){
     k=a[j];
     if(k[0]!==k[2]||k[1]!==k[3])path.pathPoints[j].leftDirection=[L+k[2]*scale,T-k[3]*scale];
     if(k[0]!==k[4]||k[1]!==k[5])path.pathPoints[j].rightDirection=[L+k[4]*scale,T-k[5]*scale];
    }
   }
   p=c.parts.length===1?root:root.pathItems[0];p.evenodd=!!c.even;
   p.stroked=false;p.filled=false;root.name='LayerPort · 矢量蒙版';
   root.zOrder(ZOrderMethod.BRINGTOFRONT);p.clipping=true;g.clipped=true;clipCount++;return;
  }
  if(c.ellipse)p=g.pathItems.ellipse(top,left,w,h);
  else if(rad>0)p=g.pathItems.roundedRectangle(top,left,w,h,rad,rad);
  else p=g.pathItems.rectangle(top,left,w,h);
  p.name=c.ellipse?'LayerPort · 椭圆蒙版':'LayerPort · 裁切边界';p.filled=false;p.stroked=false;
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
   story(parent,z);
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
  if(z.kind==='group'&&z.hiddenSource===true)p.hidden=true;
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
  }else dst=app.documents.add(DocumentColorSpace.RGB,W,H);
  var openedAt=new Date().getTime();
  var boards=setup.boards||[setup],N=boards.length;
  var home=dst.artboards[0].artboardRect,cx=(home[0]+home[2])/2,cy=(home[1]+home[3])/2;
  var rects=[],cols=1,rowHeight=0,gap=48,spanX=0,spanY=0,totalH=0,yoff=0,ix;
  // Plan the entire arrangement before creating objects. The origin is at
  // the outside of the bleed; only the artboard rectangle is inset.
  for(ix=0;ix<N;ix++){
   spanX=Math.max(spanX,boards[ix].w*scale);
   spanY=Math.max(spanY,boards[ix].h*scale);
  }
  cols=Math.max(1,Math.min(N,Math.ceil(Math.sqrt(N*spanY/spanX)),Math.floor((16000+gap)/(spanX+gap))));
  var rows=Math.ceil(N/cols);
  while(rows*spanY+(rows-1)*gap>16000&&cols<N&&(cols+1)*(spanX+gap)-gap<=16000){cols++;rows=Math.ceil(N/cols)}
  var totalW=cols*(spanX+gap)-gap;totalH=rows*(spanY+gap)-gap;
  if(totalW>16000||totalH>16000)throw Error('画板组合超过 AI 画布范围，请减少画板或启用印刷尺寸。');
  var layer=dst.layers[0];layer.name='Editable · 可编辑';
  var seen={};
  for(ix=0;ix<N;ix++){
   var current=boards[ix];W=current.w*scale;H=current.h*scale;
   L=cx-totalW/2+(ix%cols)*(spanX+gap);T=cy+totalH/2-Math.floor(ix/cols)*(spanY+gap);
   var boundsAB=[L+bleed,T-bleed,L+W-bleed,T-H+bleed];
   var ab=ix?dst.artboards.add(boundsAB):dst.artboards[0];if(!ix)ab.artboardRect=boundsAB;
   var board=ab.artboardRect,tag=(N>1?(ix+1)+' · ':'')+String(current.name||'Artboard').slice(0,70);
   ab.name=tag+(plan?' · 3 mm':'');
   if(Math.abs(board[2]-board[0]-(W-bleed*2))>.01||Math.abs(board[1]-board[3]-(H-bleed*2))>.01)throw Error('画板实际尺寸不符');
   L=board[0]-bleed;T=board[1]+bleed;
   rects.push([L,T,L+W,T-H]);
   notes.push('画板 '+tag+' · '+(plan?((W-bleed*2)*25.4/72).toFixed(2)+' × '+((H-bleed*2)*25.4/72).toFixed(2)+' mm · 四边出血 3 mm':W+' × '+H+' pt'));
   var parent=layer;if(N>1){parent=layer.groupItems.add();parent.name=tag}
   for(var i=0;i<current.kids.length;i++){
    var top=current.kids[i];if(plan)scaleNode(top);
    if((plan||N>1)&&top.kind==='group'&&!top.clip&&Math.abs(top.x)<.01&&Math.abs(top.y)<.01&&Math.abs(top.w-W)<.01&&Math.abs(top.h-H)<.01)
     top.clip={x:0,y:0,w:W,h:H,radius:0};
    safePut(parent,top);
   }
  }
  dst.artboards.setActiveArtboardIndex(0);dst.selection=null;
  var populatedAt=new Date().getTime();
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
  var checkedAt=new Date().getTime();
  if(setup.ref&&!setup.outline){
   var ref=dst.layers.add();ref.name='Reference · 原稿对照';
   for(ix=0;ix<N;ix++){
    L=rects[ix][0];T=rects[ix][1];
    put(ref,{kind:'bitmap',asset:ix?'source-'+ix+'.png':'source.png',w:boards[ix].w*scale,h:boards[ix].h*scale,x:0,y:0,name:boards[ix].name,alpha:1});
   }
   dst.selection=null;dst.activeLayer=layer;ref.visible=false;ref.locked=true;
  }
  var opt=new IllustratorSaveOptions();opt.pdfCompatible=true;opt.embedLinkedFiles=true;
  if(dst.placedItems.length!==0)skipped.push('尚有外部链接，未生成交付版');
  notes.push('外部链接 '+dst.placedItems.length+' · 图片已嵌入');
  notes.push('原生矢量 '+nativeCount+' · SVG 组 '+svgCount);
  if(skipped.length){
   target=file('Partial.ai');notes.push('⚠ 未完整转换：'+skipped.join(' / '));
  }
  var saveStart=new Date().getTime();
  dst.saveAs(target,opt);
  var saveEnd=new Date().getTime();
  if(!target.exists)throw Error('AI 未写入');
  // The Mac renders the actual saved PDF-compatible pages (including bleed).
  notes.push('耗时（毫秒）新建 '+(openedAt-startedAt)+' · 重建 '+(populatedAt-openedAt)+' · 文字检查 '+(checkedAt-populatedAt)+' · 对照图 '+(saveStart-checkedAt)+' · 存盘 '+(saveEnd-saveStart));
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
   if(!p.clipping||p.parent!==group)continue;
   var b=p.geometricBounds,w=b[2]-b[0],h=b[1]-b[3],r=0;
   if(p.name!=='LayerPort · 裁切边界'){
    return {x:b[0]-L,y:T-b[1],w:w,h:h,radius:0,path:pathStr(p,b[0],b[1]),even:p.evenodd};
   }
   if(p.pathPoints.length===8){
    r=Math.min(w,h)/2;
    for(var j=0;j<8;j++){
     var pt=p.pathPoints[j].anchor;
     if(Math.abs(pt[1]-b[1])<.01)r=Math.min(r,Math.abs(pt[0]-b[0]),Math.abs(b[2]-pt[0]));
    }
   }
   return {x:b[0]-L,y:T-b[1],w:w,h:h,radius:r};
  }
  for(i=0;i<group.compoundPathItems.length;i++){
   var item=group.compoundPathItems[i];
   if(item.parent!==group||!item.pathItems.length||!item.pathItems[0].clipping)continue;
   var box=item.geometricBounds,maskData='';
   for(var k=0;k<item.pathItems.length;k++)maskData+=pathStr(item.pathItems[k],box[0],box[1]);
   return {x:box[0]-L,y:T-box[1],w:box[2]-box[0],h:box[1]-box[3],radius:0,path:maskData,even:item.pathItems[0].evenodd};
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
   if(a.typename==='CompoundPathItem'&&a.pathItems.length&&a.pathItems[0].clipping)continue;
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
 notes.push('Illustrator 用时 '+((new Date().getTime()-startedAt)/1000).toFixed(2)+' s');
 write(file('report.txt'),[result].concat(setup.notes||[]).concat(notes).join('\n'));
 if(result!=='OK')alert('LayerPort\n'+result);
 return result;
})();
