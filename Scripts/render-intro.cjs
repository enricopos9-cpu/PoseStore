// Run from the project root with playwright-core, three 0.180 and ffmpeg.
const {chromium}=require('playwright-core'),fs=require('fs'),path=require('path'),{spawn}=require('child_process')
const three=path.resolve(path.dirname(require.resolve('three')),'..')
;(async()=>{
 const b=await chromium.launch({channel:'chrome',args:['--enable-webgl','--enable-unsafe-swiftshader']})
 try{
 const p=await b.newPage()
 p.on('pageerror',console.error)
 p.on('console',m=>{if(m.type()==='error') console.error(m.text())})
 await p.route('http://intro.local/**',async route=>{
  const file=new URL(route.request().url()).pathname
  if(file==='/')return route.fulfill({contentType:'text/html',body:`<script type="importmap">{"imports":{"three":"/build/three.module.js","three/addons/":"/examples/jsm/"}}</script><script>window.poseIcon="data:image/svg+xml;base64,${fs.readFileSync('Scripts/Pose.svg').toString('base64')}"</script><script type=module src="/intro.mjs"></script>`})
  if(file==='/intro.mjs')return route.fulfill({path:'Scripts/intro.mjs',contentType:'application/javascript'})
  if(!file.startsWith('/build/')&&!file.startsWith('/examples/jsm/'))return route.abort()
  return route.fulfill({path:three+file,contentType:'application/javascript'})
 })
 await p.goto('http://intro.local/')
 await p.waitForFunction(()=>!!window.draw,null,{timeout:15000})
 const preview=process.argv.includes('--preview')
 const enc=preview?null:spawn(process.env.FFMPEG||'ffmpeg',['-loglevel','error','-y','-f','image2pipe','-framerate','30','-i','-','-an','-vcodec','libx264','-preset','fast','-crf','16','-pix_fmt','yuv420p','-movflags','+faststart','App/PoseIntro.mp4'],{stdio:['pipe','ignore','inherit']})
 for(const i of preview?[0,34,48,65,84,110]:Array.from({length:117},(_,i)=>i)){
  const data=await p.evaluate(({i,preview})=>{
   window.draw(i/30)
   const canvas=document.querySelector('canvas')
   if(!preview)return canvas.toDataURL('image/jpeg',.98).split(',')[1]
   const small=document.createElement('canvas');small.width=324;small.height=576
   small.getContext('2d').drawImage(canvas,0,0,324,576)
   return small.toDataURL().split(',')[1]
  },{i,preview})
  const bytes=Buffer.from(data,'base64')
  if(preview)fs.writeFileSync(path.join(process.env.TEMP,'poseframe'+i+'.png'),bytes)
  else if(!enc.stdin.write(bytes))await new Promise(r=>enc.stdin.once('drain',r))
 }
 if(enc){
  enc.stdin.end()
  const status=await new Promise(r=>enc.on('exit',r))
  if(status)throw Error('ffmpeg '+status)
 }
 }finally{await b.close()}
})()
