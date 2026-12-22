import * as THREE from "three";
import {GLTFLoader} from "three/addons/loaders/GLTFLoader.js";

const IDLE_URL="https://www.innerscene.com/api/library/idle-standing-sam-3d-person-animated-1f9f1217/download";
const WALK_URL="https://www.innerscene.com/api/library/relaxed-walk-sam-3d-person-animated-732f1206/download";

export class PlayerAvatar {
  constructor(scene){
    this.scene=scene;
    this.root=new THREE.Group();
    this.root.position.set(0,0,20);
    scene.add(this.root);
    this.loader=new GLTFLoader();
    this.mixer=null;
    this.idleAction=null;
    this.walkAction=null;
    this.walkLoading=null;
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
        node.castShadow=!matchMedia("(max-width: 900px), (pointer: coarse)").matches;
        node.receiveShadow=!matchMedia("(max-width: 900px), (pointer: coarse)").matches;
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

  async ensureWalkAnimation(){
    if(this.walkAction||this.walkLoading||!this.mixer)return this.walkLoading;
    // Avoid downloading a second ~20 MB animated GLB on memory-constrained phones.
    if(matchMedia("(max-width: 900px), (pointer: coarse)").matches)return null;
    this.walkLoading=this.loader.loadAsync(WALK_URL).then(gltf=>{
      const clip=gltf.animations?.[0];
      if(!clip)throw new Error("Walk GLB contains no animation clip");
      this.walkAction=this.mixer.clipAction(clip);
      this.walkAction.enabled=true;
      this.walkAction.setEffectiveWeight(1);
      this.walkAction.play();
      if(this.wasMoving){
        if(this.idleAction)this.walkAction.crossFadeFrom(this.idleAction,.22,false);
      }else this.walkAction.paused=true;
      return this.walkAction;
    }).catch(error=>{
      console.error("CC0 walk animation failed to load; keeping the real character idle.",error);
      this.walkLoading=null;
      return null;
    });
    return this.walkLoading;
  }

  update(dt,position,yaw,moving,sprinting,crouching=false){
    this.root.position.copy(position);
    this.root.rotation.y=yaw;
    this.root.scale.y=crouching ? .78 : 1;
    if(!this.ready)return;
    const isMoving=Boolean(moving);
    if(isMoving!==this.wasMoving){
      if(isMoving){
        if(this.walkAction){
          this.walkAction.paused=false;
          this.walkAction.reset().play();
          if(this.idleAction)this.idleAction.crossFadeTo(this.walkAction,.2,false);
        }else this.ensureWalkAnimation();
      }else if(this.walkAction){
        if(this.idleAction){
          this.idleAction.reset().play();
          this.walkAction.crossFadeTo(this.idleAction,.24,false);
        }else this.walkAction.paused=true;
      }
      this.wasMoving=isMoving;
    }
    if(isMoving&&this.walkAction)this.walkAction.timeScale=sprinting?1.45:1;
    this.mixer?.update(dt);
  }
}
