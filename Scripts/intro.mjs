import * as T from 'three'
import {RoundedBoxGeometry} from 'three/addons/geometries/RoundedBoxGeometry.js'
import {SVGLoader} from 'three/addons/loaders/SVGLoader.js'

const W=810,H=1440, pi=Math.PI
const renderer=new T.WebGLRenderer({antialias:true,preserveDrawingBuffer:true})
renderer.setSize(W,H)
document.body.appendChild(renderer.domElement)
const scene=new T.Scene(),camera=new T.OrthographicCamera(-4.5,4.5,8,-8,0.1,100)
camera.position.z=30
const group=new T.Group(), phone=new T.Group(), badge=new T.Group()
scene.add(group);group.add(phone,badge)
const V=(...a)=>new T.Vector3(...a)
const sat=x=>Math.min(1,Math.max(0,x)),ease=x=>sat(x)**2*(3-2*sat(x))
function mesh(parent,geo,mat,x=0,y=0,z=0){
 const m=new T.Mesh(geo,mat);parent.add(m);m.position.set(x,y,z);return m
}
function flat(color,other={}){return new T.MeshBasicMaterial({color,...other})}
function paint(w,h,fn){
 const c=document.createElement('canvas');c.width=w;c.height=h
 const ctx=c.getContext('2d');fn(ctx,w,h)
 const map=new T.CanvasTexture(c);map.colorSpace=T.SRGBColorSpace;return map
}
function glow(ctx,x,y,r,color){
 const g=ctx.createRadialGradient(x,y,0,x,y,r);g.addColorStop(0,color);g.addColorStop(1,'transparent')
 ctx.fillStyle=g;ctx.fillRect(x-r,y-r,2*r,2*r)
}
const backdrop=paint(900,1600,(c,w,h)=>{
 c.fillStyle='#040510';c.fillRect(0,0,w,h)
 glow(c,430,810,760,'#2d387e');glow(c,190,535,440,'#18419d');glow(c,760,1100,520,'#391674')
 glow(c,390,1410,400,'#151345')
})
mesh(scene,new T.PlaneGeometry(12,21),flat('white',{map:backdrop}),0,0,-6)
const env=paint(1024,512,(c,w,h)=>{
 const g=c.createLinearGradient(0,0,0,h)
 for(const [k,v] of [[0,'#1c2263'],[.11,'#ebfbff'],[.23,'#7798cd'],[.34,'#1d2051'],[.4,'#adbde1'],[.48,'#323854'],[.51,'#101125'],[.535,'#050514'],[.68,'#526bb7'],[.74,'#b3ebff'],[.78,'#0e1743'],[.94,'#301280'],[1,'#8587e5']])g.addColorStop(k,v)
 c.fillStyle=g;c.fillRect(0,0,w,h)
 for(let x=0;x<w;x+=256){
  c.fillStyle='#ffffff';c.fillRect(x+51,65,21,286);c.fillRect(x+79,65,4,284)
  c.fillStyle='#060820';c.fillRect(x+137,128,64,245)
  c.fillStyle='#8a70ff';c.fillRect(x+240,310,8,90)
 }
})
env.mapping=T.EquirectangularReflectionMapping
const metal=(tone='#bfcbe3')=>new T.MeshStandardMaterial({color:tone,metalness:.97,roughness:.185,envMap:env,envMapIntensity:1.55})
const chrome=metal(),edge=metal('#737faa')
const key=new T.DirectionalLight(0xe5faff,2.4);key.position.set(-4,7,3);scene.add(key)
const rim=new T.PointLight(0x24dbff,14,9);group.add(rim)
const glowmap=paint(256,256,(c)=>glow(c,128,128,128,'#ffffff'))
function flare(p,r,col,x,y,z){
 const m=mesh(p,new T.PlaneGeometry(r,r),flat(col,{map:glowmap,transparent:true,depthWrite:false,blending:T.AdditiveBlending}),x,y,z)
 return m
}
const aura=flare(group,12,'#247aff',0,-.8,-1)
const logoGlow=flare(group,4.5,'#659bff',0,5.48,-1)
// Two sculpted chrome forms suspended above the restraints.
const mark='<svg xmlns="http://www.w3.org/2000/svg"><path d="M50 24 C39 24 31 13 14 22 C-12 36 3 81 20 99 C31 111 39 98 51 98 C63 98 68 108 79 101 Q91 92 96 76 C77 68 74 44 91 33 Q78 12 56 23Z"/><path d="M49 18 Q48 -1 72 -6 Q72 14 49 18Z"/></svg>'
const silver=metal('#f6f7ff')
silver.roughness=.25;silver.envMapIntensity=1.35
silver.emissive.set(0xffffff)
silver.emissiveMap=paint(256,256,(c,w,h)=>{
 const g=c.createLinearGradient(36,208,203,18)
 for(const [x,v] of [[0,'#546389'],[.25,'#d7eaff'],[.38,'#ffffff'],[.61,'#697490'],[.87,'#202244'],[1,'#979ee4']])g.addColorStop(x,v)
 c.fillStyle=g;c.fillRect(0,0,w,h)
})
for(const path of new SVGLoader().parse(mark).paths){
 for(const shape of SVGLoader.createShapes(path)){
  const g=new T.ExtrudeGeometry(shape,{depth:7,bevelThickness:2,bevelSize:1.2,bevelSegments:6,curveSegments:26})
  g.translate(-48,-50,0);g.scale(.020,-.020,.020)
  const {position,uv}=g.attributes
  for(let i=0;i<position.count;i++)uv.setXY(i,.5+position.getX(i)/2.3,.5+position.getY(i)/2.3)
  mesh(badge,g,silver)
 }
}
const body=new T.ExtrudeGeometry(outline(4.51,9.38,.615),{depth:.30,bevelSize:.075,bevelThickness:.075,bevelSegments:6,curveSegments:26})
body.translate(0,0,-.15)
mesh(phone,body,chrome)
function outline(w,h,r){const s=new T.Shape(),x=-w/2,y=-h/2
 s.moveTo(x+r,y);s.lineTo(-x-r,y);s.absarc(-x-r,y+r,r,-pi/2,0)
 s.lineTo(-x,-y-r);s.absarc(-x-r,-y-r,r,0,pi/2);s.lineTo(x+r,-y)
 s.absarc(x+r,-y-r,r,pi/2,pi);s.lineTo(x,y+r);s.absarc(x+r,y+r,r,pi,1.5*pi)
 return s
}
function rect(w,h,r){
 const g=new T.ShapeGeometry(outline(w,h,r),32),uv=g.attributes.uv,v=g.attributes.position
 for(let i=0;i<uv.count;i++)uv.setXY(i,v.getX(i)/w+.5,v.getY(i)/h+.5)
 return g
}
mesh(phone,rect(4.54,9.41,.63),flat('#050714'),0,0,.24)
const off=paint(512,1024,(c,w,h)=>{
 const g=c.createLinearGradient(0,160,450,840)
 for(const [k,v] of [[0,'#1a243a'],[.28,'#0d1324'],[.29,'#080e20'],[.52,'#03050c'],[1,'#111033']])g.addColorStop(k,v)
 c.fillStyle=g;c.fillRect(0,0,w,h)
})
const display=rect(4.32,9.16,.52)
mesh(phone,display,flat('white',{map:off}),0,0,.249)
const screen=paint(680,1440,(c,w,h)=>{
 c.fillStyle='#05091a';c.fillRect(0,0,w,h)
 glow(c,5,490,670,'#1945ad');glow(c,660,798,620,'#5418a9');glow(c,245,0,450,'#096081')
 glow(c,320,520,320,'#133587')
 for(let i=0;i<42;i++){
  c.beginPath();c.ellipse(850,260+i*13,665,610,-.54,0,7);c.strokeStyle='rgba(121,188,255,.059)';c.lineWidth=1.2;c.stroke()
 }
})
const lit=mesh(phone,display,flat('white',{map:screen,transparent:true}),0,0,.255)
mesh(phone,rect(1.34,.38,.19),flat('#010209'),0,4.18,.27)
mesh(phone,new T.CircleGeometry(.074,32),flat('#17203d'),.49,4.18,.28)
mesh(phone,new T.CircleGeometry(.027,24),flat('#334783'),.474,4.2,.281)
for(const [x,y,h] of [[-2.345,2.65,.42],[-2.345,1.67,.76],[-2.345,.65,.76],[2.345,1.05,1.18]])
 mesh(phone,new RoundedBoxGeometry(.082,h,.22,4,.038),chrome,x,y,0)
const brand=new T.Group();phone.add(brand)
const img=new Image();img.src=window.poseIcon;await img.decode()
const iconMap=paint(512,512,c=>c.drawImage(img,0,0,512,512))
const labelMap=paint(1024,190,(c,w,h)=>{
 c.font='bold 156px "Segoe UI", Arial';c.fillStyle='#fff';c.textAlign='center';c.textBaseline='middle'
 c.fillText('PoseStore',w/2,h/2-5)
})
const icon=mesh(brand,new T.PlaneGeometry(1.4,1.4),flat('white',{map:iconMap,transparent:true}),0,.28,.31)
const label=mesh(brand,new T.PlaneGeometry(3.35,.62),flat('white',{map:labelMap,transparent:true}),0,-.83,.31)
const shock=flare(phone,6,'#49e6ff',0,1.25,.36)
const links=[],drops=[]
let seed=78
function rand(){seed=(1664525*seed+1013904223)>>>0;return seed/4294967296}
const bead=new T.SphereGeometry(1,10,7)
const sparks=[flat('#cfffff'),flat('#56dfff'),flat('#c49aff')]
const linkPath=new T.Curve()
linkPath.getPoint=function(t,out=new T.Vector3()){
 const a=t*pi*2
 return out.set(.253*Math.cos(a),.145*Math.sin(a),0)
}
const loop=new T.TubeGeometry(linkPath,44,.061,10,true)
function chain(a,b,from,to,n,twist){
 const dir=b.clone().sub(a).normalize()
 for(let j=0;j<=n;j++){
  const u=j/n,pos=a.clone().lerp(b,u)
  const m=mesh(group,loop,metal(),...pos.toArray())
  m.quaternion.setFromUnitVectors(V(1,0,0),dir)
  m.rotateX(((j+twist)%2?1.12:-.45)+.09*(rand()-.5))
  const start=from+(to-from)*u+.038*rand()
  const glow=flare(group,1.45,'#2ddaff',pos.x,pos.y,pos.z+.21)
  links.push({m,pos,start,glow})
  for(let k=0;k<8;k++){
   const p=mesh(group,bead,sparks[k%3])
   drops.push({p,pos,start:start+.05+rand()*.16,vx:(rand()-.5)*2.5,vy:rand()*1.8-1,size:.011+rand()**3*.056,life:.25+.55*rand()})
  }
 }
}
for(const side of [-1,1]){
 chain(V(side*.48,4.65,.08),V(side*2.39,2.66,.08),2.46,2.11,7,0)
 chain(V(side*2.39,2.66,.08),V(side*2.39,-.52,.28),2.11,1.78,8,1)
 const z=side<0?.54:.92
 chain(V(side*2.37,-.52,z),V(0,-2.14,z),1.78,1.27,7,0)
 chain(V(-side*.337,-2.37,z),V(-side*2.31,-3.72,z),1.36,1.89,6,1)
 chain(V(-side*2.43,-3.83,z-.22),V(-side*2.4,-3.85,-.37),1.91,2.01,2,0)
}
const dust=[]
for(let i=0;i<88;i++){
 const x=(rand()-.5)*9,y=rand()*15-7.5
 const d=mesh(scene,bead,flat('#a3d8ff',{transparent:true}),x,y,-3)
 d.scale.setScalar(rand()*.016+.004);dust.push({d,y,phase:rand()*6.28})
}
window.draw=t=>{
 const power=ease((t-.52)/.51),reveal=ease((t-.71)/.48),free=ease((t-1.98)/.98),zoom=ease((t-2.72)/.96)
 camera.zoom=.94+.06*ease(t/1.5)+zoom*1.67
 camera.position.y=.41*zoom;camera.updateProjectionMatrix()
 group.rotation.y=-.28*(1-ease(t/1.5))+.07*Math.sin(t*2)*(1-free)
 group.rotation.z=-.048*(1-ease(t/1.65))
 group.position.y=.09*Math.sin(t*3)*(1-free)
 phone.position.y=-1.05+.68*free
 phone.rotation.y=.14*Math.sin(free*pi)
 badge.position.y=5.57+free*.94
 badge.rotation.y=.23*Math.sin(t*2)
 badge.scale.setScalar(1-ease((t-2.53)/.44))
 logoGlow.material.opacity=.34*(1-free)
 rim.position.set(3*Math.sin(t*2.4),2*Math.cos(t*2.2),3)
 lit.material.opacity=power
 shock.material.opacity=Math.exp(-((t-.87)**2)/.027)*.67
 aura.material.opacity=.1+.45*power+.37*Math.sin(free*pi)
 brand.position.y=1.72-.93*free
 brand.scale.setScalar(.78+.22*reveal+.04*Math.sin(reveal*pi)-.13*zoom)
 label.material.opacity=ease((t-.86)/.36);icon.material.opacity=reveal
 for(const {m,pos,start,glow} of links){
  const u=(t-start)/.255, hot=ease((u+.58)/.8),liquid=ease(u)
  m.visible=u<1
  m.scale.set(1-liquid,1-liquid*.84,1-liquid)
  m.position.y=pos.y-.34*liquid**3
  m.material.emissive.setRGB(.22*hot**3,1.6*hot,2.8*hot)
  glow.material.opacity=hot*(1-liquid)*.67;glow.visible=glow.material.opacity>.001
 }
 for(const {p,pos,start,vx,vy,size,life} of drops){
  const a=t-start;p.visible=a>0&&a<life
  if(!p.visible)continue
  const r=size*(1-(a/life)**2)
  p.position.set(pos.x+vx*(a+.06),pos.y+vy*a-6.5*a*a,pos.z+.18)
  p.scale.set(r,r*(1+5*a),r)
 }
 for(const {d,y,phase} of dust){
  d.position.y=y+t*.18;d.material.opacity=.28+.23*Math.sin(phase+t*2)
 }
 renderer.render(scene,camera)
}
window.draw(0)
