import * as THREE from "three";
import {GLTFLoader} from "three/addons/loaders/GLTFLoader.js";

const CAR_MODEL="https://cdn.mint.gg/owned-artifacts/a60a5a2cef62fb81063937cdadca51d8dce06bd6f2336c466f22bbfd9282a922";
let sharedCarModel=null;
function loadSharedCarModel(){if(!sharedCarModel)sharedCarModel=new GLTFLoader().loadAsync(CAR_MODEL).then(gltf=>gltf.scene).catch(error=>{sharedCarModel=null;throw error});return sharedCarModel;}

export class Vehicle{
  constructor(scene,position){
    this.group=new THREE.Group();this.group.position.copy(position);scene.add(this.group);
    this.speed=0;this.fuel=100;this.engine=false;this.gear="P";this.mode="auto";
    this.handbrake=true;this.headlights=false;this.signal="off";this.hazards=false;
    this.hoodOpen=false;this.trunkOpen=false;this.health=100;this.blink=0;
    this.group.visible=false;this.ready=false;this.loadRealisticModel();
  }
  async loadRealisticModel(){
    try{
      const source=await loadSharedCarModel(),model=source.clone(true);
      const bounds=new THREE.Box3().setFromObject(model),size=bounds.getSize(new THREE.Vector3());
      model.scale.setScalar(4.25/Math.max(size.z,.001));
      const scaled=new THREE.Box3().setFromObject(model);
      model.position.set(-(scaled.min.x+scaled.max.x)/2,-scaled.min.y,-(scaled.min.z+scaled.max.z)/2);
      model.traverse(node=>{if(node.isMesh){node.castShadow=true;node.receiveShadow=true}});
      this.group.add(model);this.realisticModel=model;this.realLights=[];this.ready=true;this.group.visible=true;
      for(const x of [-.62,.62]){const light=new THREE.SpotLight(0xfff1d6,0,32,Math.PI/7,.35,1.5);light.position.set(x,.62,1.95);light.target.position.set(x,.25,13);this.group.add(light,light.target);this.realLights.push(light)}
    }catch(error){this.ready=false;this.group.visible=false;console.error("CC0 sedan failed to load; vehicle remains unavailable rather than showing placeholder geometry.",error)}
  }
  toggleEngine(){
    this.engine=!this.engine;
    if(this.engine){if(this.gear==="P")this.gear="D";this.handbrake=false}
    else{this.speed=0;this.gear="P";this.handbrake=true}
    return this.engine;
  }
  update(dt,input){
    if(this.gear==="P"||this.handbrake){this.speed=0}
    else if(this.engine&&this.fuel>0&&(this.gear==="D"||this.gear==="R")){
      const dir=this.gear==="R"?-1:1;
      this.speed+=input.throttle*dir*8*dt;
      this.speed*=Math.pow(.985,dt*60);
      if(input.brake)this.speed*=Math.pow(.82,dt*60);
      this.fuel=Math.max(0,this.fuel-Math.abs(input.throttle)*dt*.012);
    }else{
      this.speed*=Math.pow(input.brake ? 0.72 : 0.8,dt*60);
    }
    this.speed=THREE.MathUtils.clamp(this.speed,-18,48);
    this.group.translateZ(this.speed*dt);
    const steerGrip=Math.min(Math.abs(this.speed)/12,1);
    this.group.rotation.y+=input.steer*Math.sign(this.speed||1)*dt*steerGrip*.65;
    if(this.wheels)this.wheels.forEach(w=>w.rotation.y+=this.speed*dt/.38);
    this.blink+=dt;if(this.blink>0.5)this.blink=0;
    if(this.lamps)this.lamps.forEach(l=>l.intensity=this.headlights?1.8:0);
    if(this.realLights)this.realLights.forEach(l=>l.intensity=this.headlights?5:0);
    if(this.hood)this.hood.rotation.x=THREE.MathUtils.damp(this.hood.rotation.x,this.hoodOpen ? -.85 : 0,7,dt);
    if(this.trunk)this.trunk.rotation.x=THREE.MathUtils.damp(this.trunk.rotation.x,this.trunkOpen ? .8 : 0,7,dt);
  }
}
