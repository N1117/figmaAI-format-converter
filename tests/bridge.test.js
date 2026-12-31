const assert=require('node:assert/strict')
const fs=require('node:fs')
const vm=require('node:vm')
const source=fs.readFileSync('resources/bridge.jsx','utf8')
const run={family:'Inter',style:'Regular',size:4.3,tracking:0,leading:5.246,fill:[20,30,40,1]}
const row=(value,align='LEFT')=>({
 kind:'text',name:'Story',value,runs:[{...run,start:0,end:value.length}],align,
 x:10,y:20,w:96,h:15,alpha:1,joined:value.includes('\r'),rows:[{x:0,y:5}]
})
function convert(kids,mode='mrap',automated=true){
 let doc,redraws=0,alerts=0,reads=0,writes=0,checks=0,collections=0,attempts=0
 const files={}
 const mrap=()=>{throw Object.assign(new Error("1346458189 ('MRAP')"),{number:1346458189})}
 function File(path){
  if(!(this instanceof File))return new File(path)
  this.name=path.split('/').pop();this.parent={fullName:'/job'}
  this.open=()=>true;this.close=()=>{};this.write=v=>{files[this.name]=v;return true}
 }
 function pointText(anchor){
  const characters=[],pa={};let text='',alignment=0,alignmentTries=0
  function attributesFor(start,end){
   return new Proxy({},{
    get(_,key){return characters[start].characterAttributes[key]},
    set(_,key,value){
     if(key==='textFont'){
      attempts++
      if(mode==='permanent'||(mode==='styleRetry'&&attempts<8))mrap()
     }
     if(key==='size'&&mode==='lostSize')return true
     for(let i=start;i<end;i++)characters[i].characterAttributes[key]=value
     return true
    }
   })
  }
  for(const k of ['spaceBefore','spaceAfter']){
   let space=mode==='spacing'?4:0
   Object.defineProperty(pa,k,{
    get(){reads++;if(mode==='mrap')mrap();if(mode==='fault')throw Error('style failure');return space},
    set(v){writes++;space=v}
   })
  }
  Object.defineProperty(pa,'justification',{get(){return alignment},set(v){if((mode==='mrap'&&!alignmentTries++)||(mode==='retry'&&!redraws))mrap();alignment=v}})
  const tf={editable:true,anchor,paragraphs:[{paragraphAttributes:pa}],
   get contents(){return text},
   set contents(value){
    text=mode==='lost'?value.replace(/\r/,''):value
    characters.length=0
    for(let i=0;i<text.length;i++)characters.push({characterAttributes:{}})
   },
   get textRange(){
    let start=0,end=text.length
    return {paragraphAttributes:pa,get characterAttributes(){return attributesFor(start,end)},
     get justification(){return alignment},set justification(v){alignment=v},
     set start(v){start=v},set end(v){end=v},get length(){return end-start}}
   },
   uuid:'id'+doc.textFrames.length,
   createOutline(){doc.textFrames.splice(doc.textFrames.indexOf(tf),1);return {pageItems:[]}},
   characters,duplicate(){checks++;return {contents:text,remove(){}}}
  }
  doc.textFrames.push(tf)
  return tf
 }
 const layer={textFrames:{pointText}}
 const app={redraw(){redraws++},textFonts:{getByName:()=>({family:'Inter',style:'Regular',name:'Inter-Regular'})},
  documents:{add(){
   const artboards=[{artboardRect:[0,154,216,0]}];artboards.setActiveArtboardIndex=()=>{}
   return doc={artboards,layers:[layer],textFrames:[],pathItems:[],placedItems:[],rasterItems:[],
    activate(){},saveAs(f){f.exists=true;files[f.name]=true}}
  }}}
 const setup={source:'figma',name:'Test',w:216,h:154,kids,sourceText:kids.length,liveText:kids.length,automated}
 if(mode==='outline')setup.outline=true
 const env={app,File,$:{fileName:'/job/LayerPort.jsx',gc(){collections++}},UserInteractionLevel:{},CoordinateSystem:{},DocumentColorSpace:{},
  Justification:{CENTER:2,RIGHT:3},RGBColor:function(){this.typename='RGBColor'},IllustratorSaveOptions:function(){},alert(){alerts++}}
 const result=vm.runInNewContext(source.replace('/*CONFIG*/null',JSON.stringify(setup)),env)
 return {doc,redraws,alerts,reads,writes,checks,collections,attempts,files,report:files['report.txt'],result}
}
const jobs=Array.from({length:11},(_,i)=>row(i<7?'Title':'Line 1\rLine 2'))
const outlined=convert([{...row('Test'),inkColumns:[[0,3],[4,7],[8,12]]},row('A\rB')],'outline')
assert.equal(outlined.result,'OK')
assert.equal(outlined.doc.textFrames.length,0)
assert.ok(outlined.files['Illustrator.ai'])
const ok=convert(jobs)
assert.equal(ok.result,'OK')
assert.equal(ok.reads,4) // single-line text must never touch paragraph spacing
assert.equal(ok.writes,0)
assert.equal(ok.checks,11)
assert.equal(ok.collections,2)
assert.equal(ok.doc.textFrames.length,11)
assert.ok(ok.files['Illustrator.ai']&&!ok.files['Partial.ai'])
assert.equal(ok.doc.textFrames[7].contents,'Line 1\u0003Line 2')
assert.equal(ok.doc.textFrames[7].textRange.characterAttributes.leading,5.246)
assert.match(ok.report,/文字图层 11 \/ 11 · 多行文本 4/)
for(const mode of ['mrap','retry','normal','spacing']){
 const t=row('One\rTwo','CENTER')
 t.runs[0].end=4;t.runs.push({...run,fill:[230,100,50,1],start:4,end:7})
 t.samples={5:[15,160,235]}
 t.stroke=[10,25,55,1];t.weight=.4
 const res=convert([t,row('A\rB','RIGHT')],mode)
 assert.equal(res.result,'OK')
 assert.equal(res.doc.textFrames[0].textRange.justification,2)
 assert.equal(res.doc.textFrames[1].textRange.justification,3)
 assert.equal(res.doc.textFrames[0].anchor[0],58)
 assert.equal(res.doc.textFrames[1].anchor[0],106)
 const chars=res.doc.textFrames[0].characters
 assert.equal(chars[0].characterAttributes.fillColor.red,20)
 assert.equal(chars[4].characterAttributes.fillColor.red,230)
 assert.equal(chars[5].characterAttributes.fillColor.red,15)
 assert.equal(chars[6].characterAttributes.strokeWeight,.4)
 assert.equal(res.writes,mode==='spacing'?4:0)
 assert.equal(res.redraws,mode==='mrap'?2:mode==='retry'?1:0)
}
const retried=convert(jobs,'styleRetry')
assert.equal(retried.result,'OK')
assert.equal(retried.doc.textFrames.length,11)
assert.equal(retried.checks,11)
assert.match(retried.report,/复核 11 处 · 重试 1 处/)
const stuck=convert([row('Title')],'permanent')
assert.ok(stuck.attempts<100)
assert.match(stuck.result,/1 个对象转换失败/)
assert.ok(!stuck.files['Illustrator.ai'])
assert.match(convert([row('Title')],'lostSize').report,/文字样式未生效/)
for(const mode of ['fault','lost']){
 const bad=convert([row('A\rB'),row('title')],mode)
 assert.match(bad.result,/1 个对象转换失败/)
 assert.match(bad.report,/原生文字核对未通过 · 1 \/ 2/)
 assert.ok(bad.files['Partial.ai']&&!bad.files['Illustrator.ai'])
 assert.equal(bad.alerts,0)
 assert.equal(convert([row('A\rB')],mode,false).alerts,1)
}
console.log('Illustrator bridge: MRAP, alignment, spacing, lost breaks, error counts and manual alerts passed.')
