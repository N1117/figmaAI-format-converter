const fs=require("fs"),chunks=[];
function chunk(id,data){const h=Buffer.alloc(8);h.write(id);h.writeUInt32BE(data.length+8,4);return Buffer.concat([h,data]);}
for(const [name,n] of Object.entries({icp4:16,icp5:32,icp6:64,ic07:128,ic08:256,ic09:512,ic10:1024,ic11:32,ic12:64,ic13:256,ic14:512})){
 let big=n===64||n===1024||+name.slice(2)>10,a=big?n/2:n;
 chunks.push(chunk(name,fs.readFileSync('build/LayerPort.iconset/icon_'+a+'x'+a+(big?'@2x':'')+'.png')));
}
fs.writeFileSync('resources/LayerPort.icns',chunk('icns',Buffer.concat(chunks)));
