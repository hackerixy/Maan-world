import * as THREE from "three";
import {World} from "./world.js";
import {PlayerAvatar} from "./player.js";
import {loadSettings,saveSettings,defaults,renderSettings} from "./settings.js";

const $=id=>document.getElementById(id);
const mobileGraphics=matchMedia("(max-width: 900px), (pointer: coarse)").matches;
const pixelRatio=()=>Math.min(devicePixelRatio*settings.resolution,mobileGraphics?1.35:2);
const settings=loadSettings();
let renderer,rendererAA=null,scene,camera,world,avatar,activeCar=null,paused=false,thirdPerson=true;
let player=new THREE.Vector3(0,0,20),yaw=0,facingYaw=Math.PI,pitch=-.08,velocityY=0,onGround=true,crouch=false,last=performance.now(),frames=0,fpsTime=0,nextFrameAt=0;
const keys=new Set();
const touch={x:0,y:0,sprint:false,jump:false,crouch:false,gas:false,brake:false,lookId:null,lastX:0,lastY:0};
const input={throttle:0,brake:false,steer:0};
const clamp=(v,a,b)=>Math.max(a,Math.min(b,v));

function show(id){["menu","settings","game"].forEach(x=>$(x).classList.toggle("hidden",x!==id))}
function notice(s){$("notice").textContent=s;$("notice").classList.remove("hidden");setTimeout(()=>$("notice").classList.add("hidden"),3000)}
function boot(){let p=0;const timer=setInterval(()=>{$("progress-bar").style.width=(p+=20)+"%";$("loading-label").textContent=["Checking graphics…","Preparing city assets…","Loading player character…","Building roads and districts…","Ready to explore."][Math.min(p/20-1,4)];if(p>=100){clearInterval(timer);$("solo").disabled=false}},110)}
$("solo").onclick=()=>startGame();
$("multi").onclick=()=>notice("Multiplayer is planned for a future update. Online sessions are not active yet.");
$("settings-open").onclick=()=>{show("settings");renderSettings($("settings-content"),settings)};
$("settings-close").onclick=()=>show("menu");
$("settings-reset").onclick=()=>{Object.assign(settings,defaults);renderSettings($("settings-content"),settings)};
$("settings-save").onclick=()=>{saveSettings(settings);if(renderer&&rendererAA!==settings.aa){location.reload();return}show("menu")};

function startGame(){
  show("game");
  if(!renderer){
    renderer=new THREE.WebGLRenderer({canvas:$("world"),antialias:settings.aa,powerPreference:"high-performance"});rendererAA=settings.aa;
    renderer.setPixelRatio(pixelRatio());
    renderer.setSize(innerWidth,innerHeight);
    renderer.shadowMap.enabled=!mobileGraphics;renderer.shadowMap.type=THREE.PCFSoftShadowMap;
    renderer.outputColorSpace=THREE.SRGBColorSpace;
    renderer.toneMapping=THREE.ACESFilmicToneMapping;renderer.toneMappingExposure=1.12;
    scene=new THREE.Scene();
    camera=new THREE.PerspectiveCamera(settings.fov,innerWidth/innerHeight,.1,1800);
    world=new World(scene);
    avatar=new PlayerAvatar(scene);
    window.addEventListener("resize",resize);
    let resumeAfterContextRestore=false;
    $("world").addEventListener("webglcontextlost",e=>{
      e.preventDefault();resumeAfterContextRestore=!paused;
      if(!paused)setPaused(true);
      $("notice").textContent="Graphics interrupted. Waiting for recovery…";
      $("notice").classList.remove("hidden");
    });
    $("world").addEventListener("webglcontextrestored",()=>{
      $("notice").classList.add("hidden");
      if(resumeAfterContextRestore&&!$("game").classList.contains("hidden"))setPaused(false);
      resumeAfterContextRestore=false;
    });
    $("world").addEventListener("click",()=>{if(matchMedia("(pointer:fine)").matches)$("world").requestPointerLock?.()});
    $("world").addEventListener("pointerdown",lookStart);
    $("world").addEventListener("pointermove",lookMove);
    $("world").addEventListener("pointerup",lookEnd);
    $("world").addEventListener("pointercancel",lookEnd);
  }
  applySettings();paused=false;$("pause").classList.add("hidden");$("touch-controls").classList.remove("hidden");
  last=performance.now();nextFrameAt=0;requestAnimationFrame(loop);
}
function resize(){if(!renderer)return;camera.aspect=innerWidth/innerHeight;camera.updateProjectionMatrix();renderer.setPixelRatio(pixelRatio());renderer.setSize(innerWidth,innerHeight)}
function applySettings(){if(!renderer)return;renderer.setPixelRatio(pixelRatio());camera.fov=settings.fov;camera.far=1800*settings.distance;camera.updateProjectionMatrix();const size=mobileGraphics?512:settings.shadows==="high"?4096:settings.shadows==="medium"?2048:1024;world.sun.shadow.mapSize.set(size,size);if(world.sun.shadow.map){world.sun.shadow.map.dispose();world.sun.shadow.map=null}renderer.shadowMap.enabled=!mobileGraphics;world.sun.castShadow=!mobileGraphics;const hud=document.querySelector(".hud");if(hud)hud.style.display=settings.hud?"flex":"none";const map=$("minimap");if(map)map.style.display=settings.minimap?"block":"none";world.setWeather(settings.weather);$("weather").textContent=settings.weather.toUpperCase()}
function setPaused(value){if(value)clearInput();paused=value;$("pause").classList.toggle("hidden",!paused);$("touch-controls").classList.toggle("hidden",paused);document.exitPointerLock?.();if(!paused){last=performance.now();nextFrameAt=0;requestAnimationFrame(loop)}}
function lookStart(e){if(e.pointerType!=="touch"||e.clientX<innerWidth*.38)return;e.currentTarget.setPointerCapture?.(e.pointerId);touch.lookId=e.pointerId;touch.lastX=e.clientX;touch.lastY=e.clientY}
function lookMove(e){if(e.pointerId!==touch.lookId)return;const dx=e.clientX-touch.lastX,dy=e.clientY-touch.lastY;touch.lastX=e.clientX;touch.lastY=e.clientY;yaw-=dx*.006*settings.sensitivity;pitch=clamp(pitch-dy*.004*settings.sensitivity*(settings.invertY?-1:1),-1.2,.65)}
function lookEnd(e){if(e.pointerId===touch.lookId)touch.lookId=null}
window.addEventListener("keydown",e=>{
  if(e.repeat)return;
  if(["Space","ArrowUp","ArrowDown","ArrowLeft","ArrowRight"].includes(e.code))e.preventDefault();
  keys.add(e.code);
  if(e.code==="Escape"&&!$("game").classList.contains("hidden")){setPaused(!paused)}
  if(e.code==="KeyV")thirdPerson=!thirdPerson;
  if(e.code==="KeyE")interact();
  if(activeCar&&e.code==="KeyF")activeCar.toggleEngine();
  if(activeCar&&e.code==="KeyL")activeCar.headlights=!activeCar.headlights;
  if(activeCar&&e.code==="Digit1")activeCar.gear="P";
  if(activeCar&&e.code==="Digit2")activeCar.gear="R";
  if(activeCar&&e.code==="Digit3")activeCar.gear="N";
  if(activeCar&&e.code==="Digit4")activeCar.gear="D";
});
window.addEventListener("keyup",e=>keys.delete(e.code));
function clearInput(){
  keys.clear();touch.x=0;touch.y=0;touch.sprint=false;touch.jump=false;touch.crouch=false;touch.gas=false;touch.brake=false;touch.lookId=null;
  const knob=$("stick-knob");if(knob)knob.style.transform="translate(0,0)";
  document.querySelectorAll(".touch-action.pressed").forEach(el=>el.classList.remove("pressed"));
}
window.addEventListener("blur",clearInput);
document.addEventListener("visibilitychange",()=>{if(document.hidden)clearInput()});
window.addEventListener("mousemove",e=>{if(document.pointerLockElement!==$("world"))return;yaw-=e.movementX*.002*settings.sensitivity;pitch=clamp(pitch-e.movementY*.002*settings.sensitivity*(settings.invertY?-1:1),-1.2,.65)});
$("resume").onclick=()=>setPaused(false);
$("back-menu").onclick=()=>{paused=true;show("menu");$("touch-controls").classList.add("hidden");document.exitPointerLock?.()};

function interact(){
  if(!activeCar){const car=world.vehicles.find(v=>v.ready&&v.group.visible&&v.group.position.distanceTo(player)<6);if(car){activeCar=car;avatar.root.visible=false;notice("Entered vehicle · use the joystick to steer and the pedals to drive")}}
  else{
    if(Math.abs(activeCar.speed)>1.2){notice("Stop the vehicle before exiting");return}
    const car=activeCar,carPosition=car.group.position;
    const offsets=[
      new THREE.Vector3(-2.4,0,0),new THREE.Vector3(2.4,0,0),
      new THREE.Vector3(0,0,2.8),new THREE.Vector3(0,0,-2.8)
    ];
    let exitPosition=null;
    for(const offset of offsets){
      const candidate=carPosition.clone().add(offset.applyAxisAngle(new THREE.Vector3(0,1,0),car.group.rotation.y));
      world.resolvePosition(candidate,.7);
      const clearOfCars=world.vehicles.every(v=>v===car||Math.hypot(candidate.x-v.group.position.x,candidate.z-v.group.position.z)>3.1);
      const clearOfPlayerCar=Math.hypot(candidate.x-carPosition.x,candidate.z-carPosition.z)>2.1&&Math.hypot(candidate.x-carPosition.x,candidate.z-carPosition.z)<5.5;
      if(clearOfCars&&clearOfPlayerCar){exitPosition=candidate;break}
    }
    if(!exitPosition){notice("No safe space to exit here");return}
    player.copy(exitPosition);activeCar=null;avatar.root.visible=true;facingYaw=yaw+Math.PI;avatar.update(0,player,facingYaw,false,false);notice("Exited vehicle")
  }
}
function bindJoystick(){
  const base=$("stick-base"),knob=$("stick-knob");
  const move=e=>{const r=base.getBoundingClientRect(),cx=r.left+r.width/2,cy=r.top+r.height/2,dx=e.clientX-cx,dy=e.clientY-cy,max=r.width*.34,len=Math.hypot(dx,dy)||1,k=Math.min(1,max/len);touch.x=dx/Math.max(max,1)*k;touch.y=dy/Math.max(max,1)*k;knob.style.transform=`translate(${touch.x*max}px,${touch.y*max}px)`};
  base.addEventListener("pointerdown",e=>{e.preventDefault();base.setPointerCapture(e.pointerId);move(e)});
  base.addEventListener("pointermove",e=>{if(base.hasPointerCapture(e.pointerId))move(e)});
  const reset=()=>{touch.x=0;touch.y=0;knob.style.transform="translate(0,0)"};
  base.addEventListener("pointerup",reset);base.addEventListener("pointercancel",reset);
  const hold=(id,key)=>{const el=$(id);el.addEventListener("pointerdown",e=>{e.preventDefault();el.setPointerCapture?.(e.pointerId);touch[key]=true;el.classList.add("pressed")});for(const ev of ["pointerup","pointercancel","lostpointercapture"])el.addEventListener(ev,()=>{touch[key]=false;el.classList.remove("pressed")})};
  hold("touch-sprint","sprint");hold("touch-jump","jump");hold("touch-crouch","crouch");hold("touch-gas","gas");hold("touch-brake","brake");
  $("touch-interact").onclick=interact;$("touch-camera").onclick=()=>thirdPerson=!thirdPerson;
  $("touch-engine").onclick=()=>{if(activeCar){activeCar.toggleEngine();notice(activeCar.engine?"Engine started":"Engine stopped")}};
  $("touch-gear").onclick=()=>{if(activeCar){const gears=["D","R","N","P"],i=gears.indexOf(activeCar.gear);activeCar.gear=gears[(i+1)%gears.length];notice("Gear: "+activeCar.gear)}};
}
bindJoystick();

function drawMinimap(){
  const canvas=$("minimap");if(!canvas)return;
  canvas.style.display=settings.minimap?"block":"none";
  if(!settings.minimap)return;
  const ctx=canvas.getContext("2d"),w=canvas.width,h=canvas.height,cx=w/2,cy=h/2,range=220,scale=(w*.44)/range;
  ctx.clearRect(0,0,w,h);
  ctx.save();ctx.beginPath();ctx.arc(cx,cy,w*.47,0,Math.PI*2);ctx.clip();
  ctx.fillStyle="rgba(8,18,24,.82)";ctx.fillRect(0,0,w,h);
  const px=player.x,pz=player.z;
  const sx=x=>cx+(x-px)*scale,sy=z=>cy+(z-pz)*scale;
  ctx.strokeStyle="rgba(210,224,228,.28)";ctx.lineWidth=Math.max(3,18*scale);
  ctx.beginPath();ctx.moveTo(sx(0),sy(-900));ctx.lineTo(sx(0),sy(900));ctx.moveTo(sx(-900),sy(0));ctx.lineTo(sx(900),sy(0));ctx.stroke();
  ctx.strokeStyle="rgba(232,223,189,.55)";ctx.lineWidth=1.2;ctx.setLineDash([5,6]);
  ctx.beginPath();ctx.moveTo(sx(0),sy(-900));ctx.lineTo(sx(0),sy(900));ctx.moveTo(sx(-900),sy(0));ctx.lineTo(sx(900),sy(0));ctx.stroke();ctx.setLineDash([]);
  const points=[["AIRPORT",0,-105],["HOSPITAL",-135,10],["POLICE",132,54],["FUEL",125,-112]];
  for(const [name,x0,z0] of points){const x=sx(x0),y=sy(z0);if(Math.hypot(x-cx,y-cy)>w*.44)continue;ctx.fillStyle="#e4c47b";ctx.beginPath();ctx.arc(x,y,3.1,0,Math.PI*2);ctx.fill();ctx.font="bold 7px sans-serif";ctx.textAlign="center";ctx.fillStyle="#f1e7d0";ctx.fillText(name,x,y-5)}
  for(const car of world.vehicles){if(!car.ready||!car.group.visible)continue;const x=sx(car.group.position.x),y=sy(car.group.position.z);if(Math.hypot(x-cx,y-cy)>w*.46)continue;ctx.fillStyle=car===activeCar?"#f0c36b":"#8dc5d7";ctx.beginPath();ctx.arc(x,y,car===activeCar?4.5:3.2,0,Math.PI*2);ctx.fill()}
  // Map north is world -Z; the player glyph is drawn toward canvas top.
  ctx.translate(cx,cy);ctx.rotate((activeCar?activeCar.group.rotation.y:facingYaw)-Math.PI);
  ctx.fillStyle="#f5f7f4";ctx.strokeStyle="#14232b";ctx.lineWidth=2;ctx.beginPath();ctx.moveTo(0,9);ctx.lineTo(-6,-7);ctx.lineTo(0,-4);ctx.lineTo(6,-7);ctx.closePath();ctx.fill();ctx.stroke();
  ctx.restore();
  ctx.strokeStyle="rgba(235,245,247,.72)";ctx.lineWidth=2;ctx.beginPath();ctx.arc(cx,cy,w*.47,0,Math.PI*2);ctx.stroke();
  ctx.fillStyle="#dce7e9";ctx.font="700 9px sans-serif";ctx.textAlign="center";ctx.fillText("N",cx,12);
}
function loop(now){
  if(paused||$("game").classList.contains("hidden"))return;
  const requestedCap=Number(settings.fps)||0;const cap=mobileGraphics?(requestedCap>0?Math.min(requestedCap,45):45):requestedCap;if(cap>0&&now<nextFrameAt){requestAnimationFrame(loop);return}nextFrameAt=cap>0?now+1000/cap:0;
  const dt=Math.min((now-last)/1000,.05);last=now;frames++;fpsTime+=dt;
  if(fpsTime>=1){$("fps").textContent=Math.round(frames/fpsTime)+" FPS";frames=0;fpsTime=0}
  world.update(dt,player);
  const forwardInput=clamp(-(keys.has("KeyS")?1:0)+(keys.has("KeyW")?1:0)-touch.y,-1,1);
  const sideInput=clamp((keys.has("KeyD")?1:0)-(keys.has("KeyA")?1:0)+touch.x,-1,1);
  const sprint=keys.has("ShiftLeft")||touch.sprint;
  if(activeCar){
    avatar.root.visible=false;
    input.throttle=(keys.has("KeyW")||touch.y<-.2||touch.gas)?1:0;
    input.brake=keys.has("KeyS")||keys.has("Space")||touch.y>.2||touch.brake;
    input.steer=clamp(sideInput,-1,1);
    activeCar.update(dt,input);world.resolveVehicle(activeCar);player.copy(activeCar.group.position);yaw=activeCar.group.rotation.y;
  }else{
    avatar.root.visible=true;
    const speed=sprint?12:5.8;
    const forward=new THREE.Vector3(Math.sin(yaw),0,-Math.cos(yaw));
    const right=new THREE.Vector3(Math.cos(yaw),0,Math.sin(yaw));
    let moving=false;
    if(Math.abs(forwardInput)+Math.abs(sideInput)>.08){
      const magnitude=Math.hypot(forwardInput,sideInput)||1;
      const beforeX=player.x,beforeZ=player.z;
      player.addScaledVector(forward,forwardInput/magnitude*speed*dt);
      player.addScaledVector(right,sideInput/magnitude*speed*dt);
      world.resolvePosition(player,.55);
      const actualMoveX=player.x-beforeX,actualMoveZ=player.z-beforeZ;
      moving=Math.hypot(actualMoveX,actualMoveZ)>.001;
      if(moving){
        // Face the direction the collision-resolved player actually travelled,
        // not the requested input vector (which may be deflected by obstacles).
        // Model faces local +Z, so derive heading directly from world-space travel.
        const targetFacing=Math.atan2(actualMoveX,actualMoveZ);
        const angleDelta=Math.atan2(Math.sin(targetFacing-facingYaw),Math.cos(targetFacing-facingYaw));
        facingYaw+=angleDelta*(1-Math.exp(-12*dt));
      }
    }
    if((keys.has("Space")||touch.jump)&&onGround){velocityY=6.2;onGround=false}
    crouch=keys.has("KeyC")||touch.crouch;velocityY-=18*dt;player.y+=velocityY*dt;
    if(player.y<=0){player.y=0;velocityY=0;onGround=true}
    avatar.update(dt,player,facingYaw,moving,sprint,crouch);
  }
  const target=activeCar?activeCar.group.position.clone().add(new THREE.Vector3(0,1.35,0)):player.clone().add(new THREE.Vector3(0,crouch?1.05:1.55,0));
  if(thirdPerson||activeCar){
    const behind=activeCar?new THREE.Vector3(0,4.2,-8.5):new THREE.Vector3(0,3.1,6.8);
    behind.applyAxisAngle(new THREE.Vector3(0,1,0),yaw);
    camera.position.lerp(target.clone().add(behind),1-Math.pow(.001,dt));camera.lookAt(target);
  }else{camera.position.copy(target);camera.rotation.order="YXZ";camera.rotation.set(pitch,yaw,0)}
  const hour=(8+world.clock/60)%24,light=Math.max(.12,Math.sin((hour-6)/12*Math.PI));
  world.sun.intensity=light*(settings.weather==="rain"?.95:settings.weather==="cloudy"?1.55:2.35);const skyLight=.23+light*.38;scene.background.setHSL(.56,settings.weather==="fog"?.07:.2,settings.weather==="rain"?skyLight*.68:settings.weather==="cloudy"?skyLight*.84:skyLight);
  $("clock").textContent=String(Math.floor(hour)).padStart(2,"0")+":"+String(Math.floor((hour%1)*60)).padStart(2,"0");
  $("speed").textContent=Math.round(Math.abs(activeCar?.speed||0)*(settings.units==="mph"?2.23694:3.6));$("speed").nextElementSibling.textContent=settings.units==="mph"?"MPH":"KM/H";
  $("engine-state").textContent=activeCar?(activeCar.engine?"ENGINE ON":"ENGINE OFF"):"ON FOOT";
  $("gear").textContent=activeCar?.gear||"—";$("fuel").textContent=activeCar?"FUEL "+Math.round(activeCar.fuel)+"%":"—";
  $("hint").textContent=activeCar?"F ignition · joystick steer · pedals drive · E exit · V camera":"Joystick move · drag screen to look · Jump · Sprint · Enter car · V camera";
  $("touch-interact").textContent=activeCar?"EXIT":"ENTER";
  $("touch-gas").classList.toggle("hidden",!activeCar);$("touch-brake").classList.toggle("hidden",!activeCar);
  $("touch-engine").classList.toggle("hidden",!activeCar);$("touch-gear").classList.toggle("hidden",!activeCar);
  $("touch-engine").textContent=activeCar?(activeCar.engine?"ENGINE ON":"START"):"START";$("touch-gear").textContent=activeCar?activeCar.gear:"GEAR";
  $("touch-jump").classList.toggle("hidden",!!activeCar);$("touch-sprint").classList.toggle("hidden",!!activeCar);$("touch-crouch").classList.toggle("hidden",!!activeCar);
  if(now-(window.__minimapAt||0)>100){drawMinimap();window.__minimapAt=now}renderer.render(scene,camera);requestAnimationFrame(loop);
}
boot();