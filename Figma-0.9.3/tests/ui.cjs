// Offline UI controller / file and difference tests, without a browser shell.
const fs=require('node:fs'),path=require('node:path'),vm=require('node:vm'),assert=require('node:assert/strict');
const html=fs.readFileSync(path.resolve(__dirname,'../plugin/ui.html'),'utf8');
const elements={},messages=[];
for(const m of html.matchAll(/<[^>]*\bid="(\w+)"[^>]*>/g)){
 const item={checked:m[0].includes(' checked'),hidden:m[0].includes(' hidden'),value:'',replaceChildren(){},hasAttribute(k){return !!this[k]},removeAttribute(k){delete this[k]},querySelectorAll(){return []},querySelector(){return null},showModal(){this.open=true},close(){this.open=false}};
 elements[m[1]]=item;
}
const el=elements,parent={postMessage:m=>messages.push(m.pluginMessage)};
el.scale.value='4';
const env=vm.createContext({Math,parent,document:{getElementById:id=>el[id]},Option:class{},crypto:require('node:crypto').webcrypto,Blob,URL,console});
vm.runInContext(html.split('<script>')[1].split('</script>')[0],env);
const emit=pluginMessage=>env.onmessage({source:parent,data:{pluginMessage}});
(async()=>{
 assert.equal(el.scale.hidden,true);
 el.image.checked=true;el.layers.checked=false;el.image.onchange();el.save.onclick();
 emit({error:'SECRET 超出整图限制',diag:{action:'save',count:1,allowed:[2,1],ids:['frame1']}});
 assert.ok(el.dialog.open);assert.ok(!el.prompt.value.includes('SECRET'));
 el.retry.onclick();assert.equal(messages.at(-1).imageScale,2);assert.equal(messages.at(-1).ids[0],'frame1');
 const diag={count:1,action:'save',ids:['frame1'],protectedCount:0,allowed:[2,1]};
 const image={source:'figma',generator:'LayerPort 0.9.2',name:'SECRET',notes:[],imageScale:2,assets:[{w:4320,h:6060,data:'image'}]};
 emit({doc:image,diag});assert.equal(el.link.hidden,false);
 const raw=await (await fetch(el.link.href)).json();
 assert.ok(/^lp7-[a-f0-9]{32}$/.test(raw.handoff));assert.ok(el.link.download.endsWith(raw.handoff.slice(-8)+'.layerport'));
 assert.equal(raw.assets[0].data,'image');
 el.auto.checked=false;el.auto.onchange();assert.ok(!(await (await fetch(el.link.href)).json()).handoff);
 el.image.checked=false;el.layers.checked=true;el.layers.onchange();el.save.onclick();
 emit({doc:{name:'PRIVATE',source:'figma',notes:[],liveText:7,sourceText:9,originals:0},diag});
 assert.ok(el.dialog.open);assert.ok(el.prompt.value.includes('7/9'));assert.ok(!el.prompt.value.includes('PRIVATE'));
 assert.equal(messages.some(m=>m.action==='gpt'),false);
 el.gpt.onclick();assert.equal(messages.at(-1).prompt,el.prompt.value);
 el.close.onclick();el.help.onclick();el.retry.onclick();assert.equal(messages.at(-1).protect,true);
 const w=800,h=2000;
 for(let page=1;page<=3;page++){
  const ref=process.argv[2]?fs.readFileSync(path.join(process.argv[2],'ces'+page+'.raw')):Buffer.alloc(w*h*4,255);
  assert.equal(ref.length,w*h*4);
  assert.equal(env.diff(ref,ref,w,h).n,0);
  for(const [x,y] of [[340,80],[650,746],[540,1445]]){
   const test=Buffer.from(ref);
   for(let i=0;i<10;i++)for(let j=0;j<26;j++){const pixel=4*((y+i)*w+x+j);test[pixel]=ref[pixel]>127?0:255;test[pixel+3]=255}
   const r=env.diff(ref,test,w,h);
   assert.equal(r.n,260);assert.ok(Math.abs(r.x-x)<=28&&Math.abs(r.y-y)<=20);
  }
 }
 assert.equal(env.diff([255,88,14,0],[0,0,0,0],1,1).n,0);
 assert.equal(env.diff([255,255,255,255],[255,255,255,0],1,1).n,1);
 if(process.argv[2]){
  const ces=i=>fs.readFileSync(path.join(process.argv[2],'ces'+i+'.raw'));
  const r=env.diff(ces(1),ces(2),w,h);assert.ok(r.n>100);
  console.log('CES page 1 vs 2',r.n,'changed pixels, peak',r.x,r.y);
 }
 console.log('UI controller / difference tests passed.');
})().catch(e=>{console.error(e);process.exitCode=1});
