// LayerPort interchange v1. Pixel units, absolute coordinates relative to the frame.
// Mac 0.9.2 checks generator literally for automatic handoff.
// Keep the wire identifier separate from the plugin's release number.
const WIRE='LayerPort 0.9.2';
const info = s => figma.ui.postMessage({status:s});
const rgb = c => [c.r,c.g,c.b].map(x=>Math.round(x*255));
const visible = a => Array.isArray(a) ? a.filter(p=>p.visible!==false) : [];
const b64 = data => figma.base64Encode(data);
// Bound Figma render work independently of tree depth. Promise.all returns
// objects in document order even if the underlying renders finish out of order.
let active=0;
const jobs=[];
function render(task){
 return new Promise((ok,fail)=>{
  function start(){
   active++;
   function next(){active--;if(jobs.length)jobs.shift()()}
   Promise.resolve().then(task).then(v=>{next();ok(v)},e=>{next();fail(e)});
  }
  if(active<4)start();else jobs.push(start);
 });
}
function pngSize(bytes){
 const sig=[137,80,78,71,13,10,26,10];
 function uint(k){return ((bytes[k]*256+bytes[k+1])*256+bytes[k+2])*256+bytes[k+3]}
 if(!bytes||bytes.length<45||sig.some((v,i)=>bytes[i]!==v)||uint(8)!==13||
    uint(12)!==0x49484452||!uint(16)||!uint(20)||uint(bytes.length-8)!==0x49454e44)
  throw Error('PNG 数据不完整，请重新渲染。');
 return [uint(16),uint(20)];
}
const png = (node,k,abs) => render(async()=>{
 const data=await node.exportAsync({format:'PNG',useAbsoluteBounds:abs,constraint:{type:'SCALE',value:k}});
 pngSize(data);
 return data;
});
// External resources are never fetched. Let Figma render just that object.
function needsBitmap(xml){
 if(typeof xml!=='string'||!/<svg[\s>]/i.test(xml)||/<(?:image|foreignObject|filter|script|style|iframe|object|embed)\b|<!DOCTYPE|<!ENTITY|@import|\bon[a-z]+\s*=/i.test(xml))return true;
 const refs=/\b(?:href|src)\s*=\s*(["'])(.*?)\1|url\(\s*["']?([^'")]*?)["']?\s*\)/gi;
 let m;
 while((m=refs.exec(xml)))if(!/^#.+/.test((m[2]||m[3]||'').trim()))return true;
 return false;
}
function simpleClip(n,o){
 const a=n.absoluteBoundingBox,m=n.absoluteTransform;
 if(!a||!m||a.width<=0||a.height<=0)return null;
 const c={x:a.x-o.x,y:a.y-o.y,w:a.width,h:a.height,radius:typeof n.cornerRadius==='number'?n.cornerRadius:0,ellipse:n.type==='ELLIPSE'};
 const oval=c.ellipse&&(!n.arcData||(!n.arcData.innerRadius&&Math.abs(n.arcData.endingAngle-n.arcData.startingAngle)>6.28));
 if(Math.abs(m[0][1])+Math.abs(m[1][0])<.00001 && (oval||(['FRAME','COMPONENT','INSTANCE','RECTANGLE'].includes(n.type)&&typeof n.cornerRadius==='number'&&!n.cornerSmoothing)))return c;
 const paths=n.fillGeometry;
 if(!paths||paths.length!==1||!paths[0].data||!/^[-+,.0-9eEMmLlHhVvCcSsQqTtZz\s]+$/.test(paths[0].data))return null;
 c.path=paths[0].data;c.even=paths[0].windingRule==='EVENODD';
 c.matrix=[m[0][0],m[0][1],m[0][2]-o.x,m[1][0],m[1][1],m[1][2]-o.y];
 return c;
}
function hardMask(n){
 if(visible(n.effects).length||n.opacity!==1||n.maskType==='LUMINANCE')return false;
 if(n.maskType==='VECTOR')return true;
 const p=visible(n.fills);
 return !visible(n.strokes).length&&p.length===1&&p[0].type==='SOLID'&&(p[0].opacity==null||p[0].opacity===1);
}
function originalAsset(p,ctx){
 const k=p.imageHash;
 if(!ctx.pending.has(k)){
  ctx.pending.set(k,render(async()=>{
   const im=figma.getImageByHash(k);
   if(!im)return null;
   const dim=await im.getSizeAsync(),bytes=await im.getBytesAsync();
   if(!dim.width||!dim.height||!(bytes[0]===137&&bytes[1]===80||bytes[0]===255&&bytes[1]===216))return null;
   const index=ctx.assets.length;
   ctx.assets.push({w:dim.width,h:dim.height,data:b64(bytes)});
   return {index,w:dim.width,h:dim.height};
  }).catch(()=>null));
 }
 return ctx.pending.get(k);
}
async function imageLayer(n,o,d,ctx){
 const p=visible(n.fills)[0],clip=simpleClip(n,o);
 if(!clip||!p.imageHash||!['FILL','FIT','CROP'].includes(p.scaleMode)||p.rotation||p.blendMode&&p.blendMode!=='NORMAL')return null;
 if(p.filters&&Object.keys(p.filters).some(k=>Math.abs(p.filters[k])>1e-6))return null;
 const m=p.imageTransform;
 if(p.scaleMode==='CROP'&&(!m||m[0][0]<=0||m[1][1]<=0||Math.abs(m[0][1])+Math.abs(m[1][0])>.00001))return null;
 const im=await originalAsset(p,ctx);
 if(!im)return null;
 const s=(p.scaleMode==='FIT'?Math.min:Math.max)(clip.w/im.w,clip.h/im.h);
 let w=im.w*s,h=im.h*s,x=clip.x+(clip.w-w)/2,y=clip.y+(clip.h-h)/2;
 if(p.scaleMode==='CROP'){
  w=clip.w/m[0][0];h=clip.h/m[1][1];x=clip.x-m[0][2]*w;y=clip.y-m[1][2]*h;
 }
 if(Math.max(w,h)>16000||Math.max(Math.abs(x),Math.abs(y))>32000)return null;
 const img={kind:'bitmap',name:n.name+' · '+im.w+' × '+im.h+' px',imageIndex:im.index,x,y,w,h,alpha:p.opacity==null?1:p.opacity};
 d.originals++;
 return Object.assign(base(n,n.absoluteBoundingBox,o),{kind:'group',clip,kids:[img]});
}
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
async function pack(n,o,d,ctx){
 if(!n.visible || !n.opacity || !n.absoluteBoundingBox)return null;
 const b=n.absoluteBoundingBox, z=base(n,b,o), t=n.type, f=paint(visible(n.fills)), s=paint(visible(n.strokes));
 const tr=n.absoluteTransform;
 const turned=Math.abs(tr[0][1])>0.00001||Math.abs(tr[1][0])>0.00001||tr[0][0]<0||tr[1][1]<0;
 const effect=visible(n.effects).length>0||!['NORMAL','PASS_THROUGH'].includes(n.blendMode);
 const line=typeof n.strokeWeight==='number'?n.strokeWeight:0;
 const oval=t==='ELLIPSE'&&(!n.arcData||(!n.arcData.innerRadius&&Math.abs(n.arcData.endingAngle-n.arcData.startingAngle)>6.28));
 const boxShape=['RECTANGLE','FRAME','COMPONENT','INSTANCE','COMPONENT_SET'].includes(t)&&typeof n.cornerRadius==='number';
 const nativePen=!!s&&line>0&&!n.cornerSmoothing&&!turned&&(oval||boxShape);
 const fills=visible(n.fills);
 const canEmbed=!turned&&(s===null||nativePen)&&fills.length===1&&fills[0].type==='IMAGE';
 function strokeInfo(){
  return {stroke:s,weight:line,align:n.strokeAlign,cap:typeof n.strokeCap==='string'?n.strokeCap:undefined,
   join:typeof n.strokeJoin==='string'?n.strokeJoin:undefined,dash:Array.from(n.dashPattern||[])};
 }
 function strokeLayer(){
  return Object.assign(base(n,b,o),{kind:t==='ELLIPSE'?'ellipse':'rect',alpha:1,name:n.name+' · 描边',radius:n.cornerRadius||0},strokeInfo());
 }
 // Clip the content, then paint the frame's own stroke above it. The
 // original image and mask stay editable even when the image has a border.
 function withBorder(content){
  if(!nativePen)return content;
  if(!content)return Object.assign(strokeLayer(),{alpha:z.alpha});
  const outer=Object.assign({},z,{kind:'group',kids:[Object.assign({},content,{alpha:1}),strokeLayer()]});
  delete outer.clip;return outer;
 }
 const hard=edge=>{d.notes.push(n.name.slice(0,45)+' · '+edge)};
 async function flat(why,svg){
  const whole=t==='RECTANGLE'&&!effect&&!turned&&!visible(n.strokes).length;
  const r=whole?b:(n.absoluteRenderBounds||b);
  if(!r.width||!r.height)return null;
  const a=base(n,r,o); a.alpha=1;
  if(svg&&!ctx.protect){
   try{
    const xml=await render(()=>n.exportAsync({format:'SVG_STRING',svgOutlineText:false,svgIdAttribute:true,svgSimplifyStroke:false}));
    if(typeof xml==='string'&&!(xml.length>24000&&Math.max(r.width,r.height)<240)&&!needsBitmap(xml)){
      a.kind='svg';a.xml=xml;
      // Have a local transparent fallback for advanced SVGs without replacing the original vectors.
      if(/<(?:defs|linearGradient|radialGradient|clipPath|mask|g)\b|\btransform=|\bstyle=|[Aa][0-9.]/.test(xml)||(xml.match(/<path\b/g)||[]).length!==1){
       try{a.backup=b64(await png(n,Math.min(2,2400/Math.max(r.width,r.height)),false))}catch(_){}
      }
      return a;
    }
   }catch(_){}
  }
  // Use render bounds for outlined objects. Keep the requested board size unchanged.
  const detailed=svg||ctx.protect;
  const scale=Math.min(detailed?4:2,7200/Math.max(r.width,r.height),Math.sqrt(31000000/(r.width*r.height)));
  const raster=await png(n,scale,whole);
  ctx.bytes+=4*Math.ceil(raster.length/3);
  if(ctx.bytes>=590000000)throw Error('图片总量过大，请分批导出或降低倍率。');
  if(detailed){d.protectedCount++;ctx.protectedCount++}
  a.kind='bitmap';a.data=b64(raster);
  const lost=countText(n);
  if(lost){d.flatText+=lost;hard('注意，含 '+lost+' 层文字未能单独编辑')}
  hard(why+' → 局部位图');return a;
 }
 let group='children' in n && !['BOOLEAN_OPERATION','VECTOR'].includes(t);
 if(ctx.protect&&!group&&t!=='TEXT'&&visible(n.strokes).length&&!canEmbed)
  return flat('保留描边外观',false);
 if(n.isMask||(effect&&t!=='TEXT'&&!(group&&countText(n))))return flat('效果、混合模式或蒙版',false);
 if(effect)hard('保留可编辑内容，效果或混合模式需校对');
 if(group){
  const masks=n.children.filter(c=>c.visible&&c.isMask);
  const clipped=n.clipsContent;
  const complex=masks.some(c=>!hardMask(c)||!simpleClip(c,o));
  if(complex&&!countText(n)){
   const rendered=await flat('透明度或复杂蒙版',false);
   if(!rendered||!masks[0].absoluteBoundingBox)return rendered;
   const originals=(await Promise.all(n.children.filter(c=>!c.isMask).map(c=>pack(c,o,d,ctx)))).filter(Boolean);
   if(!originals.length)return rendered;
   const edit=Object.assign(base(n,b,o),{kind:'group',name:'原始素材 · 隐藏以保留蒙版效果',clip:simpleClip(masks[0],o)||undefined,kids:originals,hiddenSource:true});
   hard('已额外保留隐藏的原始素材，显示前请隐藏效果图');
   return Object.assign(z,{kind:'group',alpha:1,kids:[edit,rendered]});
  }
  if(clipped&&turned)return flat('旋转裁切框',false);
  if(complex)hard('文字蒙版按边界裁切，请核对透明度');
  const kids=[];
  if(clipped){
   z.clip=simpleClip(n,o)||{x:z.x,y:z.y,w:z.w,h:z.h,radius:0};
   if(!z.clip.path&&(typeof n.cornerRadius==='symbol'||n.cornerSmoothing))hard('异形圆角需校对');
  }
  const background=canEmbed&&!effect?await imageLayer(n,o,d,ctx):null;
  if(background){
   background.alpha=1;background.name=n.name+' · 原图背景';kids.push(background);
  }else if(f!==null||(s!==null&&!nativePen)){
   if(turned||f===false||s===false||typeof n.cornerRadius==='symbol'||(s&&!nativePen)){
    if(!countText(n))return flat('复杂容器背景',false);
    // Render just the background. Do not hide, detach or edit the source's children.
    const box=figma.createRectangle();
    try{
     box.resize(n.width,n.height);box.fills=n.fills;box.strokes=nativePen?[]:(n.strokes||[]);
     if(!nativePen){
      for(const edge of ['strokeTopWeight','strokeRightWeight','strokeBottomWeight','strokeLeftWeight'])
       if(typeof n[edge]==='number')box[edge]=n[edge];
      if(n.dashPattern)box.dashPattern=n.dashPattern;
     }
     if(line)box.strokeWeight=line;
     if(n.strokeAlign)box.strokeAlign=n.strokeAlign;
     for(const key of ['topLeftRadius','topRightRadius','bottomLeftRadius','bottomRightRadius'])if(typeof n[key]==='number')box[key]=n[key];
     box.relativeTransform=tr;
     const bg=base(n,box.absoluteRenderBounds||b,o);
     bg.kind='bitmap';bg.alpha=1;bg.name=n.name+' · 背景';bg.data=b64(await png(box,Math.min(2,7200/Math.max(b.width,b.height)),false));kids.push(bg);
    }finally{box.remove()}
   }else kids.push(Object.assign(base(n,b,o),{kind:'rect',name:n.name+' · 背景',alpha:1,fill:f,stroke:null,radius:n.cornerRadius||0}));
  }
  // Each Figma mask covers subsequent siblings up to the next mask.
  const children=Array.from(n.children);
  const pieces=await Promise.all(children.map(c=>c.isMask?null:pack(c,o,d,ctx)));
  let dest=kids;
  for(let i=0;i<children.length;i++){
   const c=children[i];
   if(c.visible&&c.isMask){
    const mb=c.absoluteBoundingBox||b;
    const clip=simpleClip(c,o)||{x:mb.x-o.x,y:mb.y-o.y,w:mb.width,h:mb.height,radius:0};
    dest=[];kids.push(Object.assign(base(c,mb,o),{kind:'group',alpha:1,clip,kids:dest}));
   }else if(pieces[i])dest.push(pieces[i]);
  }
  for(let i=kids.length-1;i>=0;i--)if(kids[i].kids&&!kids[i].kids.length)kids.splice(i,1);
  return withBorder(kids.length?Object.assign(z,{kind:'group',kids:kids}):null);
 }
 if(t==='TEXT'&&!turned&&n.characters){
  const spans=n.getStyledTextSegments(['fontName','fontSize','fills','lineHeight','letterSpacing','textCase','textDecoration']);
  const runs=[],display=displayText(n.characters,spans);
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
   if(!['ORIGINAL','UPPER','LOWER','TITLE'].includes(p.textCase)||p.textDecoration!=='NONE')hard('大小写或装饰线需校对');
   runs.push({start:display.offsets[p.start],end:display.offsets[p.end],family:p.fontName.family,style:p.fontName.style,size:size,fill:col,leading:lh,tracking:tracking,gradient:grad||undefined});
  }
  if(!runs.length)return null;
  z.kind='text';z.runs=runs;z.value=display.value;z.align=n.textAlignHorizontal;
  if(s&&line>0){z.stroke=s;z.weight=line}
  if(s===false)hard('复杂文字描边需校对');
  // SVG text rows preserve baselines for both single-style and mixed-style lines.
  try{
   const xml=await render(()=>n.exportAsync({format:'SVG_STRING',svgOutlineText:false,useAbsoluteBounds:true}));
   let rows=readRows(xml,z.value);
   if(!rows.length&&z.value!==n.characters){
    rows=readRows(xml,n.characters).map(row=>{
     const start=display.offsets[row.start],end=display.offsets[row.start+row.value.length];
     return {x:row.x,y:row.y,start,value:z.value.slice(start,end)};
    });
   }
   if(rows.length){
    z.rows=rows;
    if(rows.length>1)hard('已记录 '+rows.length+' 行基线');
   }
  }catch(_){}
  if(!z.rows)hard('段落重排需校对');
  if(n.characters.trim())d.liveText++;
  return z;
 }
 if(canEmbed){
  const original=await imageLayer(n,o,d,ctx);
  if(original)return withBorder(original);
  hard('此图片需要渲染外观，无法直接嵌入原图');
 }
 if(t==='RECTANGLE'&&f===false)return flat('图片或渐变背景',false);
 if(!turned&&f!==false&&s!==false&&(!s||nativePen)&&!n.cornerSmoothing&&
   ((t==='RECTANGLE'&&boxShape)||oval)){
   if(!s&&!f)return null;
   return Object.assign(z,{kind:t==='ELLIPSE'?'ellipse':'rect',fill:f,radius:n.cornerRadius||0},strokeInfo());
 }
 return flat('图片、旋转文字或复杂外观',t!=='TEXT'&&!visible(n.fills).some(v=>v.type==='IMAGE'));
}
// Figma characters contain the typed string, while SVG typically contains
// the rendered string. Track both UTF-16 offsets, including expansions like ß.
function displayText(source,spans){
 let value='',at=0;
 const offsets=[0];
 for(const p of spans){
  if(p.start!==at||p.end>source.length||p.end<=at)throw Error('文字样式范围异常，请重新导出');
  const raw=source.slice(at,p.end);
  let out='';
  for(const ch of raw){
   const title=p.textCase==='TITLE'&&(at===0||/\s/.test(source[at-1]));
   const next=p.textCase==='UPPER'||title?ch.toUpperCase():p.textCase==='LOWER'?ch.toLowerCase():ch;
   out+=next;at+=ch.length;offsets[at]=value.length+out.length;
  }
  // Keep contextual casing, e.g. final sigma, on a single style span.
  value+=p.textCase==='LOWER'?raw.toLowerCase():out;
 }
 if(at!==source.length)throw Error('文字样式范围不完整，请重新导出');
 return {value,offsets};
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
 const out=[],normalized=value.replace(/[\u00a0\u202f]/g,' ');let pos=0;
 for(const p of pieces){
  let start=normalized.indexOf(p.str.replace(/[\u00a0\u202f]/g,' '),pos);
  if(start<0||value.slice(pos,start).trim())return [];
  let row=out[out.length-1];
  if(!row||Math.abs(row.y-p.y)>=0.2){
   row={x:p.x,y:p.y,value:value.slice(start,start+p.str.length),start:start};out.push(row);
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
// Read IHDR rather than assuming Figma rendered the requested scale.
async function imageBoard(n,b,scale,ctx){
 const limit=8192,area=32000000;
 const w=Math.ceil(b.width*scale),h=Math.ceil(b.height*scale);
 if(![1,2,3,4].includes(scale)||Math.max(w,h)>limit||w*h>area)
  throw Error(n.name+' 超过单张图片限制（长边 8192 px，3200 万像素），请降低倍率或拆分画框。');
 const bytes=await png(n,scale,true);
 const dims=pngSize(bytes),W=dims[0],H=dims[1];
 if(W>limit||H>limit||W*H>area||Math.abs(W-b.width*scale)>1||Math.abs(H-b.height*scale)>1)
  throw Error(n.name+' 未能按 '+scale+'× 渲染，请降低倍率后重试。');
 const ref=await png(n,Math.min(1,2048/Math.max(b.width,b.height)),true);
 ctx.bytes+=4*(Math.ceil(bytes.length/3)+Math.ceil(ref.length/3));
 if(ctx.bytes>=590000000)throw Error('图片总量过大，请分批导出或降低倍率。');
 const imageIndex=ctx.assets.length;
 ctx.assets.push({w:W,h:H,data:b64(bytes)});
 return {version:2,generator:WIRE,source:'figma',name:n.name,w:b.width,h:b.height,
  imageScale:scale,ref:b64(ref),liveText:0,sourceText:0,originals:1,
  notes:['高清整图 · '+W+' × '+H+' px · '+scale+'×'],
  kids:[{kind:'bitmap',name:n.name,imageIndex,x:0,y:0,w:b.width,h:b.height,alpha:1}]};
}
async function encode(m,diag){
 const started=Date.now();
 const sel=m.id?[await figma.getNodeByIdAsync(m.id)]:m.ids?await Promise.all(m.ids.map(id=>figma.getNodeByIdAsync(id))):Array.from(figma.currentPage.selection);
 if(!sel.length)return nearby();
 diag.count=sel.length;

 if(sel.length>30)throw Error('每次最多 30 个画板，请分批导出。');
 for(const n of sel){
  if(!n)throw Error('画框已变化，请重新选择。');
  const b=n.absoluteBoundingBox;
  if(!b||b.width<=0||b.height<=0||Math.max(b.width,b.height)>16000)throw Error('请使用宽高在 0 到 16000 px 之间的画框。');
 }
 if(!m.ids&&sel.length>1)sel.sort((x,y)=>x.absoluteBoundingBox.y-y.absoluteBoundingBox.y||x.absoluteBoundingBox.x-y.absoluteBoundingBox.x);
 diag.allowed=[4,3,2,1].filter(k=>sel.every(n=>{
  const b=n.absoluteBoundingBox,w=Math.ceil(b.width*k),h=Math.ceil(b.height*k);
  return w<=8192&&h<=8192&&w*h<=32000000;
 }));
 diag.ids=sel.map(n=>n.id);
 if(!m.multi&&sel.length>1)throw Error('选中了多个图层。勾选「多画板」或只选一个画框。');
 const ctx={pending:new Map(),assets:[],bytes:0,protectedCount:0,protect:m.protect===true};
 if(m.imageScale&&!diag.allowed.includes(m.imageScale))throw Error('超出整图限制（长边 8192 px，3200 万像素）。');
 const boards=[];
 for(let i=0;i<sel.length;i++){
  const n=sel[i],b=n.absoluteBoundingBox;
  diag.board=i+1;diag.w=Math.round(b.width);diag.h=Math.round(b.height);
  if(m.imageScale){
   info('渲染高清整图 '+(i+1)+' / '+sel.length+' · '+m.imageScale+'×');
   boards.push(await imageBoard(n,b,m.imageScale,ctx));
   continue;
  }
  const d={version:1,generator:WIRE,source:'figma',name:n.name,w:b.width,h:b.height,notes:[],kids:[],sourceText:countText(n),liveText:0,flatText:0,protectedCount:0,originals:0};
  info('读取图层、字体与原图   '+(i+1)+' / '+sel.length+'   '+n.name);
  const parts=await Promise.all([pack(n,b,d,ctx),png(n,Math.min(1,4096/Math.max(d.w,d.h)),true)]);
  if(!parts[0])throw Error(n.name+' 的内容为空。');
  d.kids=[parts[0]];d.ref=b64(parts[1]);
  d.notes.unshift('原生文字 '+d.liveText+' / '+d.sourceText+' 层 · 原图 '+d.originals+' 处'+(d.sourceText>d.liveText?'，请检查未保留的文字':''));
  if(d.protectedCount)d.notes[0]+=' · 局部转图 '+d.protectedCount+' 处';
  delete d.protectedCount;
  boards.push(d);
 }
 const sum=k=>boards.reduce((a,v)=>a+v[k],0);
 const out=boards.length===1?boards[0]:{generator:WIRE,source:'figma',name:boards[0].name+' 等 '+boards.length+' 个画板',w:boards[0].w,h:boards[0].h,boards,notes:boards.map(p=>p.name+' · '+p.notes[0]),liveText:sum('liveText'),sourceText:sum('sourceText'),originals:sum('originals')};
 if(m.imageScale)out.imageScale=m.imageScale;
 if(ctx.assets.length)out.assets=ctx.assets;
 if(ctx.assets.length||boards.length>1)out.version=2;
 out.exportMs=Date.now()-started;
 diag.protectedCount=ctx.protectedCount;
 figma.ui.postMessage({doc:out,diag});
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
   if(a.clip&&a.clip.path){
    const c=a.clip,mask=figma.createVector();
    parent.insertChild(parent.children.indexOf(kids[0]),mask);
    mask.vectorPaths=[{windingRule:c.even?'EVENODD':'NONZERO',data:c.path}];
    mask.x=c.x;mask.y=c.y;mask.fills=[color([0,0,0])];mask.strokes=[];
    mask.name='剪贴蒙版';n=figma.group([mask].concat(kids),parent);
    mask.isMask=true;mask.maskType='VECTOR';
   }else if(a.clip){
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
figma.showUI(__html__,{width:390,height:576,themeColors:true});
let exporting=false;
figma.ui.onmessage=async m=>{
 const diag={action:m.action};
 if(m.action==='save'&&exporting)return;
 try{
  if(m.action==='save'){
   exporting=true;
   await encode(m,diag);
  }else if(m.action==='wake'&&/^lp7-[a-f0-9]{32}$/.test(m.token)){
   try{await figma.openExternal('layerport://'+(m.image?'image':'receive')+'/'+m.token)}
   catch(_){info('已请求保存。若 Mac 没有响应，请将文件拖入 LayerPort，再点生成。')}
  }else if(m.action==='nearby')nearby();
  else if(m.action==='load')await decode(m.doc);
  else if(m.action==='gpt'&&typeof m.prompt==='string'&&m.prompt.length<=1600){
   try{await figma.openExternal('https://chatgpt.com/?q='+encodeURIComponent(m.prompt))}
   catch(_){info('无法打开 ChatGPT，请复制诊断文字。')}
  }
 }catch(e){figma.ui.postMessage({error:String(e),diag})}
 finally{if(m.action==='save')exporting=false}
};
