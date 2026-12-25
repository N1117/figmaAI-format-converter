// LayerPort interchange v1. Pixel units, absolute coordinates relative to the frame.
const info = s => figma.ui.postMessage({status:s});
const rgb = c => [c.r,c.g,c.b].map(x=>Math.round(x*255));
const visible = a => Array.isArray(a) ? a.filter(p=>p.visible!==false) : [];
const b64 = data => figma.base64Encode(data);
const png = (node,k,abs) => node.exportAsync({format:'PNG',useAbsoluteBounds:abs,constraint:{type:'SCALE',value:k}});
function base(node,b,o){
 return {name:node.name,x:b.x-o.x,y:b.y-o.y,w:b.width,h:b.height,alpha:node.opacity==null?1:node.opacity};
}
function paint(a){
 if(!a.length) return null;
 if(a.length!==1||a[0].type!=='SOLID')return false;
 return rgb(a[0].color).concat(a[0].opacity==null?1:a[0].opacity);
}
// Only count nonempty, visible text. A masked image subgroup must never
// cause neighbouring text nodes to be baked into its PNG.
function countText(n){
 if(!n.visible||n.opacity===0)return 0;
 if(n.type==='TEXT')return n.characters.trim()?1:0;
 if(!('children' in n))return 0;
 return n.children.reduce((v,c)=>v+countText(c),0);
}
function linearFill(p){
 if(!p||p.type!=='GRADIENT_LINEAR'||!p.gradientStops.length)return null;
 const m=p.gradientTransform[0];
 return {axis:[m[0],m[1],m[2]],stops:p.gradientStops.map(g=>({at:g.position,color:rgb(g.color).concat(g.color.a)}))};
}
async function pack(n,o,d){
 if(!n.visible || !n.opacity || !n.absoluteBoundingBox)return null;
 const b=n.absoluteBoundingBox, z=base(n,b,o), t=n.type, f=paint(visible(n.fills)), s=paint(visible(n.strokes));
 const tr=n.absoluteTransform;
 const turned=Math.abs(tr[0][1])>0.00001||Math.abs(tr[1][0])>0.00001||tr[0][0]<0||tr[1][1]<0;
 const effect=visible(n.effects).length>0||!['NORMAL','PASS_THROUGH'].includes(n.blendMode);
 const line=typeof n.strokeWeight==='number'?n.strokeWeight:0;
 const hard=edge=>{d.notes.push(n.name.slice(0,45)+' · '+edge)};
 async function flat(why,svg){
  const whole=t==='RECTANGLE'&&!effect&&!turned&&!s;
  const r=whole?b:(n.absoluteRenderBounds||b);
  if(!r.width||!r.height)return null;
  const a=base(n,r,o); a.alpha=1;
  if(svg){
   try{
    const xml=await n.exportAsync({format:'SVG_STRING',svgOutlineText:false,svgIdAttribute:true,svgSimplifyStroke:false});
    if(typeof xml==='string'&&!(xml.length>24000&&Math.max(r.width,r.height)<240)&&!/<(?:image|foreignObject|filter)\b/i.test(xml)){
      a.kind='svg';a.xml=xml;
      // Have a local transparent fallback for advanced SVGs without replacing the original vectors.
      if(/<(?:defs|linearGradient|radialGradient|clipPath|mask|g)\b|\btransform=|\bstyle=|[Aa][0-9.]/.test(xml)||(xml.match(/<path\b/g)||[]).length!==1){
       try{a.backup=b64(await png(n,Math.min(2,2400/Math.max(r.width,r.height)),false))}catch(_){}
      }
      return a;
    }
   }catch(_){}
  }
  a.kind='bitmap';a.data=b64(await png(n,Math.min(2,7200/Math.max(r.width,r.height)),whole));
  const lost=countText(n);
  if(lost){d.flatText+=lost;hard('注意，含 '+lost+' 层文字未能单独编辑')}
  hard(why+' → 局部位图');return a;
 }
 let group='children' in n && !['BOOLEAN_OPERATION','VECTOR'].includes(t);
 if(n.isMask||(effect&&t!=='TEXT'&&!(group&&countText(n))))return flat('效果、混合模式或蒙版',false);
 if(effect)hard('保留可编辑内容，效果或混合模式需校对');
 if(group){
  const masked=n.children.some(c=>c.visible&&c.isMask);
  const clipped=n.clipsContent&&(n.cornerRadius!==0||n.children.some(c=>{
    if(!c.visible)return false;
    const r=c.absoluteRenderBounds;
    return r&&(r.x<b.x-.05||r.y<b.y-.05||r.x+r.width>b.x+b.width+.05||r.y+r.height>b.y+b.height+.05);
  }));
  if(masked&&!countText(n))return flat('蒙版图像',false);
  if(clipped&&turned)return flat('旋转裁切框',false);
  if(masked)hard('文字蒙版按边界裁切，请核对透明度');
  const kids=[];
  if(clipped||masked){
   const mask=masked?n.children.find(c=>c.visible&&c.isMask):n;
   const mb=mask.absoluteBoundingBox||b;
   z.clip={x:mb.x-o.x,y:mb.y-o.y,w:mb.width,h:mb.height,radius:typeof mask.cornerRadius==='number'?mask.cornerRadius:0,ellipse:mask.type==='ELLIPSE'};
   if(typeof mask.cornerRadius==='symbol'||mask.cornerSmoothing)hard('异形圆角需校对');
  }
  if(f!==null||s!==null){
   if(turned||f===false||s===false||typeof n.cornerRadius==='symbol'){
    if(!countText(n))return flat('复杂容器背景',false);
    // Render just the background. Do not hide, detach or edit the source's children.
    const box=figma.createRectangle();
    try{
     box.resize(n.width,n.height);box.fills=n.fills;box.strokes=n.strokes||[];
     if(line)box.strokeWeight=line;
     if(n.strokeAlign)box.strokeAlign=n.strokeAlign;
     for(const key of ['topLeftRadius','topRightRadius','bottomLeftRadius','bottomRightRadius'])if(typeof n[key]==='number')box[key]=n[key];
     box.relativeTransform=tr;
     const bg=base(n,box.absoluteRenderBounds||b,o);
     bg.kind='bitmap';bg.alpha=1;bg.name=n.name+' · 背景';bg.data=b64(await png(box,Math.min(2,7200/Math.max(b.width,b.height)),false));kids.push(bg);
    }finally{box.remove()}
   }else kids.push(Object.assign(base(n,b,o),{kind:'rect',name:n.name+' · 背景',alpha:1,fill:f,stroke:s,weight:line,align:n.strokeAlign,radius:n.cornerRadius||0}));
  }
  for(const c of n.children){if(c.isMask)continue;const k=await pack(c,o,d);if(k)kids.push(k)}
  if(!kids.length)return null;
  return Object.assign(z,{kind:'group',kids:kids});
 }
 if(t==='TEXT'&&!turned&&n.characters){
  const spans=n.getStyledTextSegments(['fontName','fontSize','fills','lineHeight','letterSpacing','textCase','textDecoration']);
  const runs=[];
  for(const p of spans){
   const paints=visible(p.fills),grad=paints.length===1?linearFill(paints[0]):null;
   let col=paint(paints);
   if(grad){
    col=grad.stops[0].color.slice();col[3]*=paints[0].opacity==null?1:paints[0].opacity;
    hard('渐变以逐字颜色近似，文字可编辑');
   }else if(!col){
    const solid=paints.find(v=>v.type==='SOLID');
    if(!solid)return flat('文字填充',false);
    col=paint([solid]);hard('多重填充保留纯色');
   }
   const size=p.fontSize;
   const lh=p.lineHeight.unit==='AUTO'?size*1.2:(p.lineHeight.unit==='PERCENT'?size*p.lineHeight.value/100:p.lineHeight.value);
   const tracking=p.letterSpacing.unit==='PERCENT'?p.letterSpacing.value*10:p.letterSpacing.value*1000/size;
   if(p.textCase!=='ORIGINAL'||p.textDecoration!=='NONE')hard('大小写或装饰线需校对');
   runs.push({start:p.start,end:p.end,family:p.fontName.family,style:p.fontName.style,size:size,fill:col,leading:lh,tracking:tracking,gradient:grad||undefined});
  }
  if(!runs.length)return null;
  z.kind='text';z.runs=runs;z.value=n.characters;z.align=n.textAlignHorizontal;
  if(s&&line>0){z.stroke=s;z.weight=line}
  if(s===false)hard('复杂文字描边需校对');
  // SVG text rows preserve baselines for both single-style and mixed-style lines.
  try{
   const xml=await n.exportAsync({format:'SVG_STRING',svgOutlineText:false,useAbsoluteBounds:true});
   const rows=readRows(xml,n.characters);
   if(rows.length){
    z.rows=rows;
    if(rows.length>1)hard('已记录 '+rows.length+' 行基线');
   }
  }catch(_){}
  if(!z.rows)hard('段落重排需校对');
  if(n.characters.trim())d.liveText++;
  return z;
 }
 if(t==='RECTANGLE'&&f===false)return flat('图片或渐变背景',false);
 if(!turned&&f!==false&&s!==false&&(!s||line>0)&&!(n.dashPattern||[]).length&&!n.cornerSmoothing&&
   ((t==='RECTANGLE'&&typeof n.cornerRadius==='number')||(t==='ELLIPSE'&&(!n.arcData||(!n.arcData.innerRadius&&Math.abs(n.arcData.endingAngle-n.arcData.startingAngle)>6.28))))){
   if(!s&&!f)return null;
   return Object.assign(z,{kind:t==='ELLIPSE'?'ellipse':'rect',fill:f,stroke:s,align:n.strokeAlign,weight:line,radius:n.cornerRadius||0});
 }
 return flat('图片、旋转文字或复杂外观',t!=='TEXT'&&!visible(n.fills).some(v=>v.type==='IMAGE'));
}
function unescapeXML(v){
 return v.replace(/&#(x?[\da-fA-F]+);/g,(_,c)=>String.fromCodePoint(c[0]==='x'?parseInt(c.slice(1),16):Number(c))).replace(/&lt;/g,'<').replace(/&gt;/g,'>').replace(/&quot;/g,'"').replace(/&apos;/g,"'").replace(/&amp;/g,'&');
}
function readRows(xml,value){
 if(/<(?:text|tspan|g)\b[^>]*\btransform\s*=/.test(xml))return [];
 const re=/<tspan\b([^>]*)>([^<]*)<\/tspan>/g,pieces=[];
 let hit;
 while((hit=re.exec(xml))){
  const x=hit[1].match(/\bx="([-+.0-9]+)"/),y=hit[1].match(/\by="([-+.0-9]+)"/);
  let str=unescapeXML(hit[2]).replace(/[\r\n]+$/g,'');
  if(!str.trim())continue;
  if(!x||!y||!isFinite(+x[1])||!isFinite(+y[1]))return [];
  pieces.push({x:+x[1],y:+y[1],str:str});
 }
 pieces.sort((a,b)=>Math.abs(a.y-b.y)<0.2?a.x-b.x:a.y-b.y);
 // Match rendered fragments to UTF-16 source ranges, keeping leading spaces and avoiding
 // any character substitutions. Reject uncertain rows so the Mac can fit a paragraph.
 const out=[];let pos=0;
 for(const p of pieces){
  let start=value.indexOf(p.str,pos);
  if(start<0||value.slice(pos,start).trim())return [];
  let row=out[out.length-1];
  if(!row||Math.abs(row.y-p.y)>=0.2){
   row={x:p.x,y:p.y,value:p.str,start:start};out.push(row);
  }else{
   if(/[\r\n]/.test(value.slice(pos,start)))return [];
   row.value=value.slice(row.start,start+p.str.length);
  }
  pos=start+p.str.length;
 }
 return value.slice(pos).trim()?[]:out;
}
function nearby(){
 const b=figma.viewport.bounds,options=[];
 function check(nodes){
  for(const c of nodes){
   if(!c.visible)continue;
   if(c.type==='SECTION'){check(c.children);continue}
   const a=c.absoluteBoundingBox;
   if(c.type==='FRAME'&&a&&a.x<b.x+b.width&&a.x+a.width>b.x&&a.y<b.y+b.height&&a.y+a.height>b.y)
    options.push({id:c.id,name:c.name,w:Math.round(a.width),h:Math.round(a.height)});
  }
 }
 check(figma.currentPage.children);
 if(!options.length)throw Error('请先选一个画框或组，再点导出。');
 figma.ui.postMessage({options:options.slice(0,30)});
}
async function encode(id){
 const sel=id?[await figma.getNodeByIdAsync(id)]:figma.currentPage.selection;
 if(!sel.length)return nearby();
 if(sel.length!==1)throw Error('请只选一个画框或组，多项可先编组。');
 const n=sel[0];if(!n)throw Error('画框已变化，请重新选择。');
 const b=n.absoluteBoundingBox;
 if(!b||b.width<=0||b.height<=0||Math.max(b.width,b.height)>16000)throw Error('请使用宽高在 0 到 16000 px 之间的画框。');
 const d={version:1,generator:'LayerPort 0.6',source:'figma',name:n.name,w:b.width,h:b.height,notes:[],kids:[],sourceText:countText(n),liveText:0,flatText:0};
 info('正在读取图层与字体…');
 const root=await pack(n,b,d);if(!root)throw Error('所选内容为空。');
 d.kids=[root];
 d.notes.unshift('原生文字 '+d.liveText+' / '+d.sourceText+' 层'+(d.sourceText>d.liveText?'，请检查未保留的文字':''));
 info('正在生成原稿校样…');
 d.ref=b64(await png(n,Math.min(1,4096/Math.max(d.w,d.h)),true));
 figma.ui.postMessage({doc:d});
}
const color=c=>({type:'SOLID',color:{r:c[0]/255,g:c[1]/255,b:c[2]/255},opacity:c.length>3?c[3]:1});
function size(n,w,h){ n.resize(Math.max(.01,w),Math.max(.01,h)) }
async function decode(d){
 if(!d||d.version!==1||d.source!=='illustrator'||!Array.isArray(d.kids)||!(d.w>0&&d.h>0&&d.w<=16000&&d.h<=16000))throw Error('请选择由 Illustrator 导出的 .layerport 文件。');
 const all=(await figma.listAvailableFontsAsync()).map(f=>f.fontName);
 const norm=v=>String(v).toLowerCase().replace(/[\s_-]/g,'');
 const notes=(d.notes||[]).slice(),loaded={};
 async function font(r){
  const k=norm(r.family)+norm(r.style);
  if(loaded[k])return loaded[k];
  let a=all.find(f=>norm(f.family)+norm(f.style)===k);
  if(!a){notes.push('字体替换 · '+r.family+' '+r.style);a=all.find(f=>norm(f.family)===norm(r.family))||{family:'Inter',style:'Regular'}}
  await figma.loadFontAsync(a);loaded[k]=a;return a;
 }
 let count=0;
 async function make(a,parent){
  if(++count>10000)throw Error('图层较多，请拆分画板。');
  let n;
  if(a.kind==='group'){
   const kids=[];
   for(const c of a.kids){const child=await make(c,parent);if(child)kids.push(child)}
   if(!kids.length)return null;
   if(a.clip){
    const c=a.clip;
    n=figma.createFrame();parent.appendChild(n);n.fills=[];size(n,c.w,c.h);
    n.x=c.x;n.y=c.y;n.clipsContent=true;
    n.cornerRadius=Math.max(0,Math.min(c.w/2,c.h/2,c.radius||0));
    for(const child of kids){
     const x=child.x-c.x,y=child.y-c.y;
     n.appendChild(child);child.x=x;child.y=y;
    }
   }else n=figma.group(kids,parent);
  }else{
   if(a.kind==='text'){
    n=figma.createText();parent.appendChild(n);
    n.fontName=await font(a.runs[0]);n.characters=a.value;
    for(const r of a.runs){
     if(r.end<=r.start)continue;
     n.setRangeFontName(r.start,r.end,await font(r));
     n.setRangeFontSize(r.start,r.end,r.size);
     n.setRangeFills(r.start,r.end,[color(r.fill)]);
     if(r.leading>0)n.setRangeLineHeight(r.start,r.end,{unit:'PIXELS',value:r.leading});
     if(r.tracking)n.setRangeLetterSpacing(r.start,r.end,{unit:'PERCENT',value:r.tracking/10});
    }
    if(a.area){n.textAutoResize='HEIGHT';size(n,a.w,a.h)}
    n.textAlignHorizontal=a.align||'LEFT';
   }else if(a.kind==='bitmap'){
    n=figma.createRectangle();parent.appendChild(n);size(n,a.w,a.h);
    n.fills=[{type:'IMAGE',scaleMode:'FILL',imageHash:figma.createImage(figma.base64Decode(a.data)).hash}];
   }else if(a.kind==='path'){
    n=figma.createVector();parent.appendChild(n);
    n.vectorPaths=[{windingRule:a.even?'EVENODD':'NONZERO',data:a.path}];
    n.fills=a.fill?[color(a.fill)]:[];n.strokes=a.stroke?[color(a.stroke)]:[];
    if(a.stroke){n.strokeWeight=a.weight;n.strokeAlign='CENTER';n.strokeCap=a.cap||'NONE';n.strokeJoin=a.join||'MITER';if(a.dash)n.dashPattern=a.dash}
   }else throw Error('不支持的图层 '+a.kind);
   n.x=a.x;n.y=a.y;
  }
  n.name=a.name||a.kind;n.opacity=a.alpha==null?1:a.alpha;return n;
 }
 const page=figma.createFrame(); page.name=d.name+' · AI';page.fills=[];size(page,d.w,d.h);
 page.x=Math.round(figma.viewport.center.x-d.w/2);page.y=Math.round(figma.viewport.center.y-d.h/2);
 try{
  for(const k of d.kids)await make(k,page);
  if(d.ref){
   const img=await make({kind:'bitmap',w:d.w,h:d.h,x:0,y:0,name:'原稿对照 · 打开眼睛查看',data:d.ref},page);
   img.visible=false;img.locked=true;
  }
  figma.currentPage.selection=[page];figma.viewport.scrollAndZoomIntoView([page]);
  const preview=b64(await png(page,Math.min(1,4096/Math.max(d.w,d.h)),true));
  figma.ui.postMessage({preview:preview,ref:d.ref,notes:notes,status:'已导入 '+d.name});
 }catch(e){page.remove();throw e}
}
figma.showUI(__html__,{width:362,height:464,themeColors:true});
figma.ui.onmessage=async m=>{try{if(m.action==='save')await encode(m.id);else if(m.action==='nearby')nearby();else if(m.action==='load')await decode(m.doc)}catch(e){figma.ui.postMessage({error:String(e)})}};
