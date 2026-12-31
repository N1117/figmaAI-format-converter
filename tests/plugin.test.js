const vm=require('vm'),fs=require('fs'),assert=require('assert');
let msgs=[],nodes=[];
const stub=()=>({resize(w,h){this.width=w;this.height=h},appendChild(c){nodes.push(c)},setRangeFontName(){},setRangeFontSize(){},setRangeFills(){},setRangeLineHeight(){},setRangeLetterSpacing(){},exportAsync:async()=>Buffer.from('test'),remove(){}});
const figma={showUI(){},ui:{postMessage:m=>msgs.push(m)},currentPage:{selection:[]},
 base64Decode:s=>Buffer.from(s,'base64'),base64Encode:b=>b.toString('base64'),listAvailableFontsAsync:async()=>[{fontName:{family:'Helvetica Neue',style:'Bold'}}],
 loadFontAsync:async()=>{},createFrame:stub,createText:stub,createRectangle:stub,createVector:stub,group:stub,createImage:()=>({hash:'mock'}),viewport:{center:{x:0,y:0},scrollAndZoomIntoView(){}}};
const env={figma,__html__:''};
vm.runInNewContext(fs.readFileSync('plugin/code.js','utf8'),env);
const mixed=env.readRows('<text><tspan x="0" y="34">Works</tspan><tspan x="126" y="34"> &#x2014; 皮革</tspan><tspan x="1" y="88">Text</tspan></text>','Works — 皮革\nText');
assert.equal(mixed.length,2);
assert.equal(mixed[0].value,'Works — 皮革');assert.equal(mixed[1].start,11);
assert.equal(env.readRows('<tspan x="0" y="25">lost</tspan>','lost words').length,0);
const base={name:'框',visible:true,opacity:1,absoluteTransform:[[1,0,4],[0,1,9]],absoluteBoundingBox:{x:4,y:9,width:400,height:300},blendMode:'NORMAL',exportAsync:async()=>Buffer.from('test')};
const fill=[{type:'SOLID',color:{r:1,g:.5,b:0}}];
const text={...base,type:'TEXT',name:'中文',characters:'中文 & A',getStyledTextSegments:()=>[{start:0,end:6,fontName:{family:'PingFang SC',style:'Regular'},fontSize:18,letterSpacing:{unit:'PIXELS',value:0},lineHeight:{unit:'AUTO'},fills:fill,textCase:'ORIGINAL',textDecoration:'NONE'}],exportAsync:async()=>'<svg><text><tspan x="8.25" y="18.5">中文 &amp; A</tspan></text></svg>'};
(async()=>{
 const literal='Quét mã QR để tham gia nhóm Zalo hỗ trợ sau bán hàng của\u00a0xTool';
 for(const rendered of [literal,literal.toUpperCase()]){
  const tag={...text,characters:literal,getStyledTextSegments:()=>[{...text.getStyledTextSegments()[0],end:literal.length,textCase:'UPPER'}],
   exportAsync:async()=>'<svg><text><tspan x="0" y="34.65">'+rendered.slice(0,35)+'</tspan><tspan x="0" y="78.47">'+rendered.slice(36).replace(/\u00a0/,' ')+'</tspan></text></svg>'};
  const layer=await env.pack(tag,{x:0,y:0},{notes:[],liveText:0},{});
  assert.equal(layer.value,literal.toUpperCase());
  assert.deepEqual(layer.rows.map(r=>r.value),['QUÉT MÃ QR ĐỂ THAM GIA NHÓM ZALO HỖ','TRỢ SAU BÁN HÀNG CỦA\u00a0XTOOL']);
  assert.equal(layer.rows[1].start,36);
 }
 const casing=env.displayText('straße X😀',[{start:0,end:6,textCase:'UPPER'},{start:6,end:10,textCase:'LOWER'}]);
 assert.equal(casing.value,'STRASSE x😀');assert.equal(casing.offsets[6],7);assert.equal(casing.offsets[10],11);
 console.log('Displayed case, wrapped baselines, nonbreaking space and expanded style ranges OK');
 figma.currentPage.selection=[{...base,type:'FRAME',cornerRadius:0,children:[{...base,type:'RECTANGLE',cornerRadius:6,fills:fill},text,{...base,type:'VECTOR',exportAsync:async()=>'<svg><path d="M0 0 L1 2"/></svg>'},{...base,type:'ELLIPSE',effects:[{type:'DROP_SHADOW'}]}]}];
 await figma.ui.onmessage({action:'save'});let d=msgs.pop();assert(!d.error,d.error);let k=d.doc.kids[0].kids;assert.deepEqual(k.map(x=>x.kind),['rect','text','svg','bitmap']);assert.equal(k[1].rows[0].value,'中文 & A');assert.equal(k[1].rows[0].y,18.5);
 console.log('Mock Figma export OK including mixed Chinese and XML chars, SVG, effects');
 const grad={type:'GRADIENT_LINEAR',gradientTransform:[[1,0,0],[0,1,0]],gradientStops:[{position:0,color:{r:1,g:0,b:0,a:1}},{position:1,color:{r:0,g:0,b:1,a:1}}]};
 const heading={...text,getStyledTextSegments:()=>text.getStyledTextSegments().map(z=>({...z,fills:[grad]}))};
 const maskGroup={...base,type:'GROUP',children:[{...base,type:'RECTANGLE',isMask:true},{...base,type:'RECTANGLE'}]};
 const card={...base,type:'FRAME',clipsContent:true,cornerRadius:22,children:[maskGroup,heading,{...base,type:'GROUP',children:[text]}]};
 figma.currentPage.selection=[card];
 await figma.ui.onmessage({action:'save'});const packed=msgs.pop();assert(!packed.error,packed.error);
 assert.equal(packed.doc.liveText,2);assert.equal(packed.doc.sourceText,2);assert.equal(packed.doc.flatText,0);
 const cardOut=packed.doc.kids[0];assert.equal(cardOut.clip.radius,22);assert.deepEqual(cardOut.kids.map(t=>t.kind),['group','text','group']);
 assert(cardOut.kids[0].kids[0].hiddenSource && cardOut.kids[0].kids[1].kind==='bitmap');
 assert.deepEqual(cardOut.kids[1].runs[0].gradient.axis,[1,0,0]);assert.equal(cardOut.kids[2].kids[0].kind,'text');
 console.log('Rounded clip, image mask, linear-gradient type and nested live text preserved.');
 const img=Buffer.from([137,80,78,71]),stats={reads:0};
 figma.getImageByHash=k=>({getBytesAsync:async()=>{stats.reads++;return img},getSizeAsync:async()=>({width:1600,height:800})});
 const photo={...base,type:'RECTANGLE',cornerRadius:0,fills:[{type:'IMAGE',imageHash:'photo',scaleMode:'FILL'}]};
 const crop={...photo,fills:[{...photo.fills[0],scaleMode:'CROP',imageTransform:[[.4,0,.25],[0,.5,.1]]}]};
 const mask={...base,type:'RECTANGLE',isMask:true,cornerRadius:18,fills:fill};
 const ellipse={...mask,type:'ELLIPSE',cornerRadius:0};
 const twoMasks={...base,type:'FRAME',children:[text,mask,photo,ellipse,crop]};
 figma.currentPage.selection=[twoMasks,{...twoMasks,name:'B'}];
 await figma.ui.onmessage({action:'save'});assert(msgs.pop().error.includes('多画板'));
 await figma.ui.onmessage({action:'save',multi:true});let batch=msgs.pop();assert(batch.doc,batch.error);
 let output=batch.doc;
 assert.equal(output.version,2);assert.equal(output.boards.length,2);assert.equal(output.originals,4);assert.equal(stats.reads,1);
 assert.equal(output.assets.length,1);assert.equal(output.assets[0].w,1600);
 let parts=output.boards[0].kids[0].kids;assert.deepEqual(parts.map(p=>p.kind),['text','group','group']);
 assert.equal(parts[1].clip.radius,18);assert(parts[2].clip.ellipse);
 let orig=parts[1].kids[0].kids[0],cropped=parts[2].kids[0].kids[0];
 assert.deepEqual([orig.x,orig.y,orig.w,orig.h],[-100,0,600,300]);
 assert.deepEqual([cropped.x,cropped.y,cropped.w,cropped.h],[-250,-60,1000,600]);
 assert.equal(orig.imageIndex,cropped.imageIndex);
 figma.currentPage.selection=[photo];await figma.ui.onmessage({action:'save',original:false});assert.equal(msgs.pop().doc.kids[0].kind,'group');
 assert(!fs.readFileSync('plugin/ui.html','utf8').includes('id="original"'));
 const stroke={strokes:[{...fill[0],opacity:.08}],strokeWeight:1.25,strokeAlign:'OUTSIDE',strokeJoin:'ROUND',dashPattern:[4,3]};
 figma.currentPage.selection=[{...photo,...stroke,opacity:.7}];
 await figma.ui.onmessage({action:'save'});let border=msgs.pop().doc.kids[0];
 assert.equal(border.alpha,.7);assert(!border.clip);assert.equal(border.kids[0].alpha,1);
 assert(border.kids[0].clip);assert.equal(border.kids[0].kids[0].imageIndex,0);
 assert.equal(border.kids[1].stroke[3],.08);assert.equal(border.kids[1].weight,1.25);assert.deepEqual(border.kids[1].dash,[4,3]);
 const photoFrame={...photo,...stroke,type:'FRAME',clipsContent:true,opacity:.6,children:[text]};
 figma.currentPage.selection=[photoFrame];
 await figma.ui.onmessage({action:'save'});const framedPhoto=msgs.pop().doc.kids[0];
 assert.equal(framedPhoto.alpha,.6);assert.equal(framedPhoto.kids[0].alpha,1);
 assert.equal(framedPhoto.kids[0].kids[0].kids[0].imageIndex,0);assert.equal(framedPhoto.kids[0].kids[1].kind,'text');
 assert.equal(framedPhoto.kids[1].stroke[3],.08);
 const styled={...text,characters:'正文高亮',getStyledTextSegments:()=>[.65,.96].map((opacity,i)=>({...text.getStyledTextSegments()[0],start:2*i,end:2*i+2,fills:[{...fill[0],opacity}]}))};
 figma.currentPage.selection=[{...base,type:'FRAME',cornerRadius:6,clipsContent:true,children:[styled],fills:fill,...stroke}];
 await figma.ui.onmessage({action:'save'});const framed=msgs.pop().doc.kids[0];
 assert.equal(framed.kids[1].align,'OUTSIDE');assert(framed.kids[0].clip&&!framed.clip);
 assert.equal(framed.kids[0].kids[0].stroke,null);
 assert.deepEqual(framed.kids[0].kids[1].runs.map(r=>r.fill[3]),[.65,.96]);
 console.log('Originals always on, bordered image, frame-stroke clipping, dashes and per-range highlight alpha OK');
 let opened=[];figma.openExternal=url=>opened.push(url);
 await figma.ui.onmessage({action:'wake',token:'../unsafe'});assert(!opened.length);
 await figma.ui.onmessage({action:'wake',token:'lp7-'+'1'.repeat(32)});assert.equal(opened[0],'layerport://receive/lp7-'+'1'.repeat(32));
 await figma.ui.onmessage({action:'wake',image:true,token:'lp7-'+'2'.repeat(32)});assert.equal(opened[1],'layerport://image/lp7-'+'2'.repeat(32));
 const bitmapFrame={...base,type:'FRAME',absoluteBoundingBox:{x:17,y:20,width:800,height:2000},
  get children(){throw Error('must bypass layer traversal')},
  exportAsync:async opt=>{
   assert.equal(opt.format,'PNG');assert.equal(opt.useAbsoluteBounds,true);
   const bytes=Buffer.alloc(33);bytes[0]=137;bytes[1]=80;bytes.write('IHDR',12);
   bytes.writeUInt32BE(800*opt.constraint.value,16);bytes.writeUInt32BE(2000*opt.constraint.value,20);return bytes;
  }};
 for(const scale of [1,2,3,4]){
  figma.currentPage.selection=[bitmapFrame,bitmapFrame,bitmapFrame];
  await figma.ui.onmessage({action:'save',multi:true,imageScale:scale});
  const flat=msgs.pop();assert(flat.doc,flat.error);assert.equal(flat.doc.imageScale,scale);
  assert.equal(flat.doc.assets.length,3);
  flat.doc.boards.forEach((b,i)=>{
   assert.deepEqual([b.w,b.h,b.kids.length,b.kids[0].kind,b.kids[0].imageIndex],[800,2000,1,'bitmap',i]);
   assert.deepEqual([flat.doc.assets[i].w,flat.doc.assets[i].h],[800*scale,2000*scale]);
  });
 }
 figma.currentPage.selection=[{...base,absoluteBoundingBox:{width:4000,height:5000}}];
 await figma.ui.onmessage({action:'save',imageScale:4});assert.match(msgs.pop().error,/降低倍率/);
 console.log('Image transfer: 1–4x PNG, multi-artboard, memory cap, no SVG traversal, dedicated handoff OK');
 console.log('Multiple boards, mask scopes, ellipse/rounded corners, original image sizing, deduplication, handoff ticket OK');
 figma.viewport.bounds={x:0,y:0,width:500,height:400};figma.currentPage.children=[{...card,id:'mock-frame'}];figma.currentPage.selection=[];
 await figma.ui.onmessage({action:'save'});assert.equal(msgs.pop().options[0].id,'mock-frame');
 const round={kind:'group',name:'Round trip',clip:{x:5,y:8,w:200,h:120,radius:12},kids:[{...cardOut.kids[1],x:35,y:48}]};
 await figma.ui.onmessage({action:'load',doc:{source:'illustrator',version:1,w:2160,h:3030,name:'Print',kids:[round]}});
 const back=msgs.pop();assert(back.preview,back.error);
 const clip=nodes.find(x=>x.clipsContent);assert(clip&&clip.cornerRadius===12);
 const editable=nodes.find(x=>x.characters);assert(editable.x===30&&editable.y===40);nodes=[];
 let rev=JSON.parse(fs.readFileSync('tests/Figma.layerport','utf8'));
 await figma.ui.onmessage({action:'load',doc:rev});let result=msgs.pop();assert(result.preview,result.error);assert.equal(nodes.filter(n=>n.characters).length,4);assert.equal(nodes.filter(n=>n.vectorPaths).length,5);console.log('AI 2025 actual exchange to mock Figma import: 4 text + 5 paths OK')
})();
