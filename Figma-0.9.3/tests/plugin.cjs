// Offline contract tests. Figma's native renderer is mocked, not exercised.
const fs=require('node:fs'),path=require('node:path'),vm=require('node:vm'),assert=require('node:assert/strict');
const root=path.resolve(__dirname,'../plugin');
const messages=[],urls=[],renders=[],nodes=new Map();
const figma={
 ui:{postMessage:m=>messages.push(m)},showUI:()=>{},openExternal:u=>urls.push(u),
 currentPage:{selection:[]},getNodeByIdAsync:async id=>nodes.get(id),base64Encode:b=>Buffer.from(b).toString('base64')
};
const env=vm.createContext({figma,__html__:'',console});
vm.runInContext(fs.readFileSync(path.join(root,'code.js'),'utf8'),env);
new vm.Script(fs.readFileSync(path.join(root,'ui.html'),'utf8').split('<script>')[1].split('</script>')[0]);
const manifest=JSON.parse(fs.readFileSync(path.join(root,'manifest.json'),'utf8'));
assert.equal(manifest.id,'1599261225173201001');
assert.deepEqual(manifest.networkAccess.allowedDomains,['none']);
function mockPNG(w,h){
 const b=Buffer.alloc(45);b.set([137,80,78,71,13,10,26,10]);b.writeUInt32BE(13,8);b.write('IHDR',12);
 b.writeUInt32BE(Math.round(w),16);b.writeUInt32BE(Math.round(h),20);b.write('IEND',37);return b;
}
function make(id,w=800,h=2000,x=0){
 const b={x,y:0,width:w,height:h};
 const n={id,name:id,type:'VECTOR',absoluteBoundingBox:b,absoluteRenderBounds:b,absoluteTransform:[[1,0,x],[0,1,0]],visible:true,opacity:1,blendMode:'NORMAL',fills:[],strokes:[],effects:[],
  async exportAsync(opts){
   renders.push(opts);
   if(opts.format==='PNG')return mockPNG(w*opts.constraint.value,h*opts.constraint.value);
   return this.xml||'<svg><path d="M1 2L3 4"/></svg>';
  }};
 nodes.set(id,n);return n;
}
async function run(sel,opts={}){
 messages.length=0;renders.length=0;figma.currentPage.selection=sel;
 await figma.ui.onmessage({action:'save',...opts});return messages.at(-1);
}
(async()=>{
 const frames=[make('C',800,2000,1600),make('B',800,2000,800),make('A')];
 let r=await run(frames,{imageScale:4});assert.match(r.error,/多个图层/);
 r=await run([],{imageScale:4,multi:true,ids:r.diag.ids});
 assert.equal(r.doc.boards.map(b=>b.name).join(''),'ABC');
 assert.equal(r.doc.generator,'LayerPort 0.9.2');assert.equal(r.doc.assets.length,3);
 r.doc.boards.forEach((p,i)=>{assert.equal(p.kids[0].imageIndex,i);assert.equal(p.w,800);assert.equal(p.h,2000);assert.equal(r.doc.assets[i].w,3200);assert.equal(r.doc.assets[i].h,8000)});
 const big=make('big',2160,3030);
 r=await run([frames[0],big],{multi:true,imageScale:4});
 assert.equal(r.diag.allowed[0],2);assert.match(r.error,/整图限制/);assert.equal(renders.length,0);
 r=await run([big],{imageScale:2});assert.equal(r.doc.assets[0].w,4320);
 const bad=make('truncated');bad.exportAsync=async()=>mockPNG(800,2000).subarray(0,38);
 assert.match((await run([bad],{imageScale:1})).error,/PNG/);
 bad.exportAsync=async()=>mockPNG(800,2000);assert.match((await run([bad],{imageScale:4})).error,/未能/);
 const n=make('logo',50,20);n.xml='<svg><path id="中文" fill="url(#渐变)" d="M1 2L3 4"/></svg>';
 r=await run([n]);assert.equal(r.doc.kids[0].kind,'svg');
 r=await run([n],{protect:true});assert.equal(r.doc.kids[0].kind,'bitmap');assert.equal(r.diag.protectedCount,1);
 assert.ok(renders.some(o=>o.format==='PNG'&&o.constraint.value===4));
 for(const xml of ['<svg><use href="https://example.invalid"/></svg>','<svg><path fill="url(https://example.invalid)"/></svg>','<svg><script/></svg>']){
  n.xml=xml;r=await run([n]);assert.equal(r.doc.kids[0].kind,'bitmap');
 }
 const t=make('mixed',80,24);
 Object.assign(t,{type:'TEXT',characters:'AB',xml:'<svg><text><tspan x="0" y="12">AB</tspan></text></svg>',
 getStyledTextSegments(){return [0,1].map(i=>({start:i,end:i+1,fontName:{family:'Inter',style:'Bold'},fontSize:14,fills:[{type:'SOLID',color:{r:i,g:0,b:0}}],lineHeight:{unit:'AUTO'},letterSpacing:{unit:'PIXELS',value:0},textCase:'ORIGINAL',textDecoration:'NONE'}))}});
 const group=make('mixed-group');Object.assign(group,{type:'GROUP',children:[n,t]});
 r=await run([group],{protect:true});assert.equal(r.doc.liveText,1);
 const kids=r.doc.kids[0].kids;assert.equal(kids[0].kind,'bitmap');assert.equal(kids[1].kind,'text');
 assert.equal(kids[1].runs[1].fill[0],255);
 await figma.ui.onmessage({action:'wake',token:'lp7-'+'f'.repeat(32),image:true});
 assert.equal(urls[0],'layerport://image/lp7-'+'f'.repeat(32));
 await figma.ui.onmessage({action:'wake',token:'lp7-bad',image:true});assert.equal(urls.length,1);
 await figma.ui.onmessage({action:'gpt',prompt:'a? & 中文'});assert.equal(new URL(urls[1]).searchParams.get('q'),'a? & 中文');
 console.log('Plugin contract tests passed.');
})().catch(e=>{console.error(e);process.exitCode=1});
