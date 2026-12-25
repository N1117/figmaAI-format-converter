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
 const cardOut=packed.doc.kids[0];assert.equal(cardOut.clip.radius,22);assert.deepEqual(cardOut.kids.map(t=>t.kind),['bitmap','text','group']);
 assert.deepEqual(cardOut.kids[1].runs[0].gradient.axis,[1,0,0]);assert.equal(cardOut.kids[2].kids[0].kind,'text');
 console.log('Rounded clip, image mask, linear-gradient type and nested live text preserved.');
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
