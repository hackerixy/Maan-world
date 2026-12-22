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
      console.error("CC0 realistic player character failed to load; showing built-in visible fallback.",error);
      this.buildFallbackCharacter();
    }
  }

  buildFallbackCharacter(){
    const mat=(color,roughness=.78,metalness=0)=>new THREE.MeshStandardMaterial({color,roughness,metalness});
    const skin=mat(0xb98262),hair=mat(0x211c1a),jacket=mat(0x254b68),jacketTrim=mat(0x477b96),pants=mat(0x252d39),boots=mat(0x171c22),detail=mat(0xd8b36e);
    const body=new THREE.Group();this.root.add(body);this.model=body;
    const add=(geometry,material,parent,position,scale,rotation)=>{
      const mesh=new THREE.Mesh(geometry,material);mesh.position.set(...position);
      if(scale)mesh.scale.set(...scale);if(rotation)mesh.rotation.set(...rotation);
      mesh.castShadow=false;mesh.receiveShadow=false;parent.add(mesh);return mesh;
    };
    const capsule=(r,len,material,parent,pos)=>add(new THREE.CapsuleGeometry(r,len,6,16),material,parent,pos);
    const sphere=(r,material,parent,pos,scale)=>add(new THREE.SphereGeometry(r,24,18),material,parent,pos,scale);
    this.fallbackLegs=[];this.fallbackArms=[];
    for(const x of [-.14,.14]){
      const leg=new THREE.Group();leg.position.set(x,.88,0);body.add(leg);
      capsule(.105,.48,pants,leg,[0,-.28,0]);
      add(new THREE.BoxGeometry(.22,.15,.38),boots,leg,[0,-.58,.075]);
      this.fallbackLegs.push(leg);
    }
    capsule(.275,.48,jacket,body,[0,1.28,0]);
    add(new THREE.BoxGeometry(.48,.22,.31),jacketTrim,body,[0,1.31,.015]);
    add(new THREE.BoxGeometry(.045,.52,.018),detail,body,[0,1.27,.157]);
    add(new THREE.BoxGeometry(.48,.09,.3),pants,body,[0,.94,0]);
    capsule(.09,.13,skin,body,[0,1.68,0]);
    sphere(.19,skin,body,[0,1.91,0],[1,1.12,.88]);
    sphere(.195,hair,body,[0,2.015,-.012],[1.02,.57,.94]);
    add(new THREE.BoxGeometry(.3,.09,.07),hair,body,[0,1.99,.16]);
    const eye=mat(0xf3eee5),iris=mat(0x263c48);
    for(const x of [-.072,.072]){
      sphere(.026,eye,body,[x,1.93,.158],[1,1,.48]);
      sphere(.014,iris,body,[x,1.929,.173],[1,1,.5]);
    }
    for(const side of [-1,1]){
      const arm=new THREE.Group();arm.position.set(side*.34,1.48,0);body.add(arm);
      sphere(.13,jacketTrim,arm,[0,-.035,0],[1,1.05,1]);
      capsule(.085,.29,jacket,arm,[0,-.22,0]);
      capsule(.07,.22,skin,arm,[0,-.48,.012]);
      sphere(.075,skin,arm,[0,-.61,.025],[1,.9,.8]);
      this.fallbackArms.push(arm);
    }
    this.fallbackTime=0;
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
    if(this.failed&&this.fallbackLegs){
      if(isMoving)this.fallbackTime+=dt*(sprinting?13:9);
      const swing=isMoving?Math.sin(this.fallbackTime)*(sprinting?.72:.48):0;
      this.fallbackLegs[0].rotation.x=swing;this.fallbackLegs[1].rotation.x=-swing;
      this.fallbackArms[0].rotation.x=-swing*.72;this.fallbackArms[1].rotation.x=swing*.72;
      this.model.position.y=isMoving?Math.abs(Math.sin(this.fallbackTime*2))*.025:0;
    }
    if(isMoving&&this.walkAction)this.walkAction.timeScale=sprinting?1.45:1;
    this.mixer?.update(dt);
  }
}
