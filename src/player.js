import * as THREE from "three";
import { GLTFLoader } from "three/addons/loaders/GLTFLoader.js";

export class PlayerAvatar {
  constructor(scene) {
    this.root = new THREE.Group();
    this.root.position.set(0, 0, 20);
    scene.add(this.root);
    this.mixer = null;
    this.actions = {};
    this.current = "";
    this.modelReady = false;
    this.makeFallback();
    this.loadModel();
  }

  makeFallback() {
    const skin = new THREE.MeshStandardMaterial({color:0xc58f68, roughness:.82});
    const shirt = new THREE.MeshStandardMaterial({color:0x263f55, roughness:.76});
    const pants = new THREE.MeshStandardMaterial({color:0x202a35, roughness:.85});
    const shoe = new THREE.MeshStandardMaterial({color:0x111820, roughness:.9});
    this.fallback = new THREE.Group();
    const torso = new THREE.Mesh(new THREE.CapsuleGeometry(.28,.55,5,10),shirt);
    torso.position.y=1.12; this.fallback.add(torso);
    const head = new THREE.Mesh(new THREE.SphereGeometry(.19,16,12),skin);
    head.position.y=1.72; this.fallback.add(head);
    const hair = new THREE.Mesh(new THREE.SphereGeometry(.195,16,10,0,Math.PI*2,0,Math.PI*.48),new THREE.MeshStandardMaterial({color:0x202020}));
    hair.position.y=1.78; this.fallback.add(hair);
    this.limbs=[];
    for(const x of [-.14,.14]){
      const leg=new THREE.Mesh(new THREE.CapsuleGeometry(.105,.55,4,8),pants);
      leg.position.set(x,.48,0);this.fallback.add(leg);this.limbs.push(leg);
      const arm=new THREE.Mesh(new THREE.CapsuleGeometry(.085,.48,4,8),shirt);
      arm.position.set(x>0?.34:-.34,1.17,0);arm.rotation.z=x>0?-.12:.12;this.fallback.add(arm);this.limbs.push(arm);
      const foot=new THREE.Mesh(new THREE.BoxGeometry(.2,.12,.34),shoe);
      foot.position.set(x,.1,.07);this.fallback.add(foot);
    }
    this.fallback.traverse(o=>{if(o.isMesh){o.castShadow=true;o.receiveShadow=true;}});
    this.root.add(this.fallback);
  }

  async loadModel() {
    try {
      const gltf=await new GLTFLoader().loadAsync("https://threejs.org/examples/models/gltf/Soldier.glb");
      this.root.remove(this.fallback);
      this.model=gltf.scene;
      this.model.scale.setScalar(1);
      this.model.position.y=0;
      // The official three.js Soldier walk example applies a PI yaw to this asset.
      // Its authored front is local -Z; our movement/fallback convention is local +Z.
      // Keep the correction on the model child so root yaw always means world travel direction.
      this.model.rotation.y=Math.PI;
      this.model.traverse(o=>{if(o.isMesh){o.castShadow=true;o.receiveShadow=true;}});
      this.root.add(this.model);
      this.mixer=new THREE.AnimationMixer(this.model);
      for(const clip of gltf.animations)this.actions[clip.name]=this.mixer.clipAction(clip);
      this.modelReady=true;
      this.play("Idle");
    } catch(error) {
      console.warn("Character model unavailable; using built-in character.",error);
    }
  }

  play(name) {
    if(!this.mixer || !this.actions[name] || this.current===name)return;
    const next=this.actions[name];
    next.reset().fadeIn(.18).play();
    if(this.current && this.actions[this.current])this.actions[this.current].fadeOut(.18);
    this.current=name;
  }

  update(dt, position, yaw, moving, sprinting) {
    this.root.position.copy(position);
    // The movement yaw uses -Z as forward, while this avatar (and glTF) faces +Z.
    // Convert between the two conventions without reversing the turn direction.
    // This character's visible front is local +Z; yaw is the +Z heading.
    this.root.rotation.y=yaw;
    if(this.mixer){
      this.mixer.update(dt);
      this.play(moving?(sprinting?"Run":"Walk"):"Idle");
    } else if(this.limbs) {
      const swing=moving?Math.sin(performance.now()*.012)*(sprinting?.65:.38):0;
      this.limbs[0].rotation.x=swing;this.limbs[2].rotation.x=-swing;
      this.limbs[1].rotation.x=-swing*.7;this.limbs[3].rotation.x=swing*.7;
    }
  }
}