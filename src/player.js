import * as THREE from "three";
import {GLTFLoader} from "three/addons/loaders/GLTFLoader.js";

const IDLE_URL="https://www.innerscene.com/api/library/idle-standing-sam-3d-person-animated-1f9f1217/download";
const RUN_URL="https://www.innerscene.com/api/library/run-sam-3d-person-animated-fa008c06/download";

export class PlayerAvatar {
  constructor(scene){
    this.scene=scene;
    this.root=new THREE.Group();
    this.root.position.set(0,0,20);
    scene.add(this.root);
    this.loader=new GLTFLoader();
    this.mixer=null;
    this.idleAction=null;
    this.runAction=null;
    this.runLoading=null;
    this.ready=false;
    this.failed=false;
    this.wasMoving=false;
    this.loadCharacter();
  }

  async loadCharacter(){
    try{
      const gltf=await this.loader.loadAsync(IDLE_URL);
      this.model=gltf.scene;
      const bounds=new THREE.Box3().setFromObject(this.model);
      const size=bounds.getSize(new THREE.Vector3());
      const scale=1.8/Math.max(size.y,.001);
      this.model.scale.setScalar(scale);
      this.model.position.y=-bounds.min.y*scale;
      this.model.traverse(node=>{
        if(!node.isMesh)return;
        node.castShadow=true;
        node.receiveShadow=true;
        if(node.material){
          const materials=Array.isArray(node.material)?node.material:[node.material];
          for(const material of materials){
            material.roughness=Math.max(.58,material.roughness??.8);
            material.needsUpdate=true;
          }
        }
      });
      this.root.add(this.model);
      this.mixer=new THREE.AnimationMixer(this.model);
      if(gltf.animations?.length){
        this.idleAction=this.mixer.clipAction(gltf.animations[0]);
        this.idleAction.play();
      }
      this.ready=true;
      console.info("CC0 realistic Sam character loaded",{
        height:size.y,meshes:gltf.scene.children.length,animations:gltf.animations.length
      });
    }catch(error){
      this.failed=true;
      console.error("CC0 realistic player character failed to load; no procedural substitute will be shown.",error);
    }
  }

  async ensureRunAnimation(){
    if(this.runAction||this.runLoading||!this.mixer)return this.runLoading;
    this.runLoading=this.loader.loadAsync(RUN_URL).then(gltf=>{
      const clip=gltf.animations?.[0];
      if(!clip)throw new Error("Run GLB contains no animation clip");
      this.runAction=this.mixer.clipAction(clip);
      this.runAction.enabled=true;
      this.runAction.setEffectiveWeight(1);
      this.runAction.play();
      if(this.wasMoving){if(this.idleAction)this.runAction.crossFadeFrom(this.idleAction,.22,false)}
      else this.runAction.paused=true;
      return this.runAction;
    }).catch(error=>{
      console.error("CC0 run animation failed to load; keeping the real character idle.",error);
      this.runLoading=null;
      return null;
    });
    return this.runLoading;
  }

  update(dt,position,yaw,moving,sprinting,crouching=false){
    this.root.position.copy(position);
    this.root.rotation.y=yaw;
    this.root.scale.y=crouching ? .78 : 1;
    if(!this.ready)return;
    const isMoving=Boolean(moving);
    if(isMoving!==this.wasMoving){
      if(isMoving){
        if(this.runAction){
          this.runAction.paused=false;
          this.runAction.reset().play();
          if(this.idleAction)this.idleAction.crossFadeTo(this.runAction,.2,false);
        }else this.ensureRunAnimation();
      }else if(this.runAction){
        if(this.idleAction){
          this.idleAction.reset().play();
          this.runAction.crossFadeTo(this.idleAction,.24,false);
        }else this.runAction.paused=true;
      }
      this.wasMoving=isMoving;
    }
    if(isMoving&&this.runAction)this.runAction.timeScale=sprinting?1.2:1;
    this.mixer?.update(dt);
  }
}}
