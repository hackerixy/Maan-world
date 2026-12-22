import * as THREE from "three";
import {Vehicle} from "./vehicle.js";
import {GLTFLoader} from "three/addons/loaders/GLTFLoader.js";

export class World {
  constructor(scene){
    this.scene=scene;this.clock=0;this.spawnTimer=0;this.weather="clear";this.vehicles=[];this.colliders=[];this.assetLoader=new GLTFLoader();this.assetCache=new Map();this.pbrTextures=new Map();
    // Serialize GLB downloads and decoding on mobile to reduce peak memory.
    if(this.mobileGraphics || matchMedia("(max-width: 900px), (pointer: coarse)").matches){
      const load=this.assetLoader.loadAsync.bind(this.assetLoader);
      let queue=Promise.resolve();
      this.assetLoader.loadAsync=(url,...args)=>{
        const task=queue.then(()=>load(url,...args));
        queue=task.catch(()=>{});
        return task;
      };
    }
    this.mobileChunks=[];this.makeEnvironment();this.createWeatherEffects();this.spawnAirportCar();
  }
  createWeatherEffects(){
    const count=420,positions=new Float32Array(count*2*3);
    for(let i=0;i<count;i++){
      const x=(Math.random()-.5)*52,y=Math.random()*24+2,z=(Math.random()-.5)*52;
      positions.set([x,y,z,x,y-.9,z],i*6);
    }
    this.rainGeometry=new THREE.BufferGeometry();
    this.rainGeometry.setAttribute("position",new THREE.BufferAttribute(positions,3));
    this.rainMaterial=new THREE.LineBasicMaterial({color:0xc8dce8,transparent:true,opacity:.48,depthWrite:false});
    this.rain=new THREE.LineSegments(this.rainGeometry,this.rainMaterial);
    this.rain.frustumCulled=false;this.rain.visible=false;this.scene.add(this.rain);
  }
  setWeather(weather="clear"){
    const presets={
      clear:{fog:0x9aabb3,density:.00085,background:0x91a7b4,rain:false},
      cloudy:{fog:0x87959c,density:.00135,background:0x71838d,rain:false},
      rain:{fog:0x687984,density:.0022,background:0x526570,rain:true},
      fog:{fog:0xb4bec0,density:.009,background:0xaab7b9,rain:false}
    };
    const preset=presets[weather]||presets.clear;
    this.weather=weather;this.scene.fog.color.setHex(preset.fog);this.scene.fog.density=preset.density;
    this.scene.background.setHex(preset.background);this.rain.visible=preset.rain;
  }
  canvasTexture(kind){
    const c=document.createElement("canvas");c.width=512;c.height=512;
    const x=c.getContext("2d");
    if(kind==="asphalt"){
      x.fillStyle="#34383b";x.fillRect(0,0,512,512);
      for(let i=0;i<18000;i++){const v=35+Math.random()*35;x.fillStyle=`rgba(${v},${v},${v},.22)`;x.fillRect(Math.random()*512,Math.random()*512,1+Math.random()*2,1+Math.random()*2)}
      for(let i=0;i<35;i++){x.strokeStyle="rgba(12,14,15,.16)";x.lineWidth=1+Math.random()*2;x.beginPath();x.moveTo(Math.random()*512,Math.random()*512);x.lineTo(Math.random()*512,Math.random()*512);x.stroke()}
    }else if(kind==="ground"){
      x.fillStyle="#777b70";x.fillRect(0,0,512,512);
      for(let i=0;i<24000;i++){const v=Math.floor(80+Math.random()*75);x.fillStyle=`rgba(${v},${v+Math.random()*8},${v-8},.25)`;x.fillRect(Math.random()*512,Math.random()*512,1+Math.random()*3,1+Math.random()*3)}
    }else{
      x.fillStyle="#b5b4ad";x.fillRect(0,0,512,512);
      for(let i=0;i<5000;i++){x.fillStyle="rgba(70,70,70,.06)";x.fillRect(Math.random()*512,Math.random()*512,1,1)}
    }
    const t=new THREE.CanvasTexture(c);t.colorSpace=THREE.SRGBColorSpace;t.wrapS=t.wrapT=THREE.RepeatWrapping;t.anisotropy=8;return t;
  }
  mat(color,roughness=.85,metalness=0,map=null){return new THREE.MeshStandardMaterial({color,roughness,metalness,map})}
  async applyPBR(material,id,repeatX=1,repeatY=1){
    const key=id+":"+repeatX+":"+repeatY;
    let pending=this.pbrTextures.get(key);
    if(!pending){
      const loader=new THREE.TextureLoader(),resolution=matchMedia("(max-width: 900px), (pointer: coarse)").matches?"1k":"4k";
      const root="https://dl.polyhaven.org/file/ph-assets/Textures/jpg/"+resolution+"/"+id+"/"+id;
      const load=(suffix,colorSpace=null)=>loader.loadAsync(root+"_"+suffix+"_"+resolution+".jpg").then(texture=>{
        texture.wrapS=texture.wrapT=THREE.RepeatWrapping;texture.repeat.set(repeatX,repeatY);
        texture.anisotropy=this.mobileGraphics?2:8;if(colorSpace)texture.colorSpace=colorSpace;return texture;
      });
      pending=Promise.all([
        load("diff",THREE.SRGBColorSpace),
        load("nor_gl"),
        load("rough")
      ]).then(([map,normalMap,roughnessMap])=>({map,normalMap,roughnessMap}));
      this.pbrTextures.set(key,pending);
    }
    try{
      const maps=await pending;
      material.map=maps.map;material.normalMap=maps.normalMap;material.roughnessMap=maps.roughnessMap;
      material.normalScale.set(.75,.75);material.needsUpdate=true;
    }catch(error){
      this.pbrTextures.delete(key);
      console.error("CC0 high-resolution PBR texture failed to load ("+id+"); no generated texture substitute will be used.",error);
    }
  }
  makeEnvironment(){
    this.scene.background=new THREE.Color(0x91a7b4);this.scene.fog=new THREE.FogExp2(0x9aabb3,.00085);
    const hemi=new THREE.HemisphereLight(0xd9e8f0,0x51483c,1.65);this.scene.add(hemi);
    this.sun=new THREE.DirectionalLight(0xffe4c5,2.5);this.sun.position.set(-95,150,75);this.mobileGraphics=matchMedia("(max-width: 900px), (pointer: coarse)").matches;this.sun.castShadow=!this.mobileGraphics;
    this.sun.shadow.mapSize.set(this.mobileGraphics?512:2048,this.mobileGraphics?512:2048);this.sun.shadow.camera.left=-180;this.sun.shadow.camera.right=180;this.sun.shadow.camera.top=180;this.sun.shadow.camera.bottom=-180;this.sun.shadow.bias=-.00025;this.scene.add(this.sun);
    const groundMaterial=this.mat(0xffffff,1,0);this.applyPBR(groundMaterial,"grass_ground",180,180);const ground=new THREE.Mesh(new THREE.PlaneGeometry(1800,1800),groundMaterial);
    ground.rotation.x=-Math.PI/2;ground.position.y=-.1;ground.receiveShadow=true;this.scene.add(ground);
    this.road(0,0,18,900,false);this.road(0,0,900,18,true);
    this.sidewalk(0,0,22,900,false);this.sidewalk(0,0,900,22,true);
    for(let i=-8;i<=8;i++){
      const z=i*48;
      
      if(i%2===0){this.streetLight(-13,z);this.streetLight(13,z)}
    }
    this.loadLandmark("https://cdn.mint.gg/owned-artifacts/3ff748b22f7e8c63afecdd97421bcf81c8d9490cd3100fcbd8b06037a730db85",0,-105,88);this.label("INTERNATIONAL AIRPORT",0,-105,20);
    this.loadLandmark("https://cdn.mint.gg/owned-artifacts/7145cfefcea5448e0b982084d66776ac8f4704b14d091b013fff5e789a679ba0",-135,10,42);this.label("CITY HOSPITAL",-135,10,43);
    this.loadLandmark("https://cdn.mint.gg/owned-artifacts/3735a255e18f9a2669aca3b3db7bb6106250d1cbd14f56e8cbba2e0f1312b41f",132,54,42);this.label("POLICE HQ",132,54,36);
    this.loadLandmark("https://cdn.mint.gg/owned-artifacts/b038f6909c7d0a9c761937167ff3cd48758f686fc6b5ae8f3b20be8856f6ca85",125,-112,34);this.label("FUEL  /  WASH",125,-112,18);
    this.loadRealisticBuildings(this.cityBuildingPlacements());
    this.populateCityAssets();
  }
  road(x,z,w,d,vertical){
    const roadMaterial=this.mat(0xffffff,.96,0);this.applyPBR(roadMaterial,"asphalt_02",Math.max(1,w/3),Math.max(1,d/3));const mesh=new THREE.Mesh(new THREE.PlaneGeometry(w,d),roadMaterial);
    mesh.rotation.x=-Math.PI/2;mesh.position.set(x,.012,z);mesh.receiveShadow=true;this.scene.add(mesh);
    const lineMat=new THREE.MeshStandardMaterial({color:0xe8dfbd,roughness:.85});
    const dashCount=Math.floor((vertical?w:d)/14);
    for(let i=0;i<dashCount;i++){
      const dash=new THREE.Mesh(new THREE.PlaneGeometry(vertical?3.8:.18,vertical?.18:3.8),lineMat);
      dash.rotation.x=-Math.PI/2;
      dash.position.set(vertical?(-w/2+i*14):x,.025,vertical?z:(-d/2+i*14));
      this.scene.add(dash);
    }
    const edgeMat=new THREE.MeshStandardMaterial({color:0xbab8aa});
    for(const side of [-1,1]){
      const curb=new THREE.Mesh(new THREE.BoxGeometry(vertical?w:.28,.16,vertical?.28:d),edgeMat);
      curb.position.set(vertical?x:x+side*(w/2+.9),.08,vertical?z+side*(d/2+.9):z);curb.receiveShadow=true;this.scene.add(curb);
    }
  }
  sidewalk(x,z,w,d,vertical){
    const mat=this.mat(0xffffff,.9,0);this.applyPBR(mat,"concrete_pavement_02",vertical?Math.max(1,w/2):1.2,vertical?1.2:Math.max(1,d/2));
    for(const side of [-1,1]){
      const p=new THREE.Mesh(new THREE.PlaneGeometry(vertical?w:2.2,vertical?2.2:d),mat);
      p.rotation.x=-Math.PI/2;p.position.set(vertical?x:x+side*11.2,.025,vertical?z+side*11.2:z);p.receiveShadow=true;this.scene.add(p);
    }
  }
  async loadAssetInstances(path,placements){
    let pending=this.assetCache.get(path);
    if(!pending){
      const url=path.startsWith("https://")?path:"https://raw.githubusercontent.com/kayquer/kit-cidade-lowpoly/main/"+path;
      pending=this.assetLoader.loadAsync(url).then(gltf=>gltf.scene);
      this.assetCache.set(path,pending);
    }
    try{
      const source=await pending;
      for(const [x,z,targetSize,rotation=0] of placements){
        const model=source.clone(true);
        model.rotation.y=rotation;
        const initial=new THREE.Box3().setFromObject(model),size=initial.getSize(new THREE.Vector3());
        const extent=Math.max(size.x,size.z,size.y*.72,.001);
        model.scale.setScalar(targetSize/extent);
        const bounds=new THREE.Box3().setFromObject(model),center=bounds.getCenter(new THREE.Vector3());
        model.position.set(x-center.x,-bounds.min.y,z-center.z);
        model.traverse(node=>{if(node.isMesh){node.castShadow=!this.mobileGraphics;node.receiveShadow=!this.mobileGraphics;node.frustumCulled=true}});
        this.scene.add(model);if(this.mobileGraphics)this.mobileChunks.push(model);
        const box=new THREE.Box3().setFromObject(model),dimensions=box.getSize(new THREE.Vector3()),at=box.getCenter(new THREE.Vector3());
        this.colliders.push({x:at.x,z:at.z,halfX:Math.max(.5,dimensions.x/2),halfZ:Math.max(.5,dimensions.z/2)});
      }
    }catch(error){
      this.assetCache.delete(path);
      console.error("CC0 city asset failed to load ("+path+"); no substitute geometry will be generated.",error);
    }
  }
  populateCityAssets(){
    const palms=[],floweringTrees=[],shrubs=[];
    for(let i=0;i<8;i++){
      const z=-330+i*66;
      palms.push([-30,z,10,(i%2)*Math.PI]);
      palms.push([30,z+24,10,Math.PI/2+(i%2)*Math.PI]);
    }
    for(let i=0;i<8;i++){
      const z=-300+i*66;
      floweringTrees.push([-78,z,11,(i%3)*.8]);
      floweringTrees.push([78,z+28,11,(i%3)*.8]);
    }
    for(let i=0;i<8;i++)shrubs.push([-96+(i%4)*64,-90+Math.floor(i/4)*180,4,(i%2)*Math.PI]);
    this.loadAssetInstances("https://cdn.mint.gg/owned-artifacts/0a2d550bda23727dbfe230ea8859ae7fe8587d850e653f1fe4bcbc9f9b60f25f",palms);
    this.loadAssetInstances("https://cdn.mint.gg/owned-artifacts/0c9c1675458a26903928c8f747cae7e6d2fad0590261fd522e08ad9da140c621",floweringTrees);
    this.loadAssetInstances("models/vegetacao/arbustos.glb",shrubs);
    this.loadAssetInstances("https://cdn.mint.gg/owned-artifacts/2dcada134240a1f62ace0fb69f7ab27b3aed9dde77cdc9d6d7a33939144a94f8",[[-11,-11,4,0],[11,-11,4,Math.PI/2],[-11,11,4,-Math.PI/2],[11,11,4,Math.PI]]);
    this.loadAssetInstances("https://cdn.mint.gg/owned-artifacts/db6cd3212320e0353314eba727b5c4790ab1c3d92e00ccc735545bc4fb08f068",[[-52,-24,1.8,Math.PI/2],[52,24,1.8,-Math.PI/2],[-52,24,1.8,Math.PI/2],[52,-24,1.8,-Math.PI/2]]);
    this.loadAssetInstances("https://cdn.mint.gg/owned-artifacts/58b6c3b4ff924d9a81b4281f121d35411f8fa67ef6aac4f4d21b07f13bdaa461",[[-48,-32,.85,0],[48,32,.85,0],[-48,32,.85,0],[48,-32,.85,0]]);
    this.loadAssetInstances("https://mint.gg/examples/library-imports/street-fire-hydrant.glb",[[-18,-80,1.2,0],[18,80,1.2,0],[-18,80,1.2,0],[18,-80,1.2,0]]);
  }
  building(x,z,w,d,h,color=0x92999a,type="tower"){
    const palette=[color,0xb2aaa0,0x8c9ba2,0xc2bdb2,0x777f83];
    const base=palette[Math.floor(Math.random()*palette.length)];
    const body=new THREE.Mesh(new THREE.BoxGeometry(w,h,d),this.mat(base,.58,.16));
    body.position.set(x,h/2,z);body.castShadow=true;body.receiveShadow=true;this.scene.add(body);this.colliders.push({x,z,halfX:w/2,halfZ:d/2});
    const glass=this.mat(0x344e5d,.22,.62);
    const windowMat=new THREE.MeshStandardMaterial({color:0x9bb6c1,roughness:.24,metalness:.45,emissive:0x182a34,emissiveIntensity:.12});
    const floors=Math.max(1,Math.floor((h-3)/3.8)),cols=Math.max(2,Math.floor(w/3.6));
    for(let floor=0;floor<floors;floor++)for(let col=0;col<cols;col++){
      const win=new THREE.Mesh(new THREE.PlaneGeometry(Math.min(2.1,w/cols*.68),1.65),Math.random()>.78?windowMat:glass);
      win.position.set(x-w/2+(col+.5)*w/cols,2.4+floor*3.8,z+d/2+.012);this.scene.add(win);
      if(type==="terminal"){
        const side=new THREE.Mesh(new THREE.PlaneGeometry(2.3,2.1),glass);side.rotation.y=Math.PI/2;side.position.set(x+w/2+.012,3+floor*4,z-d/2+(col+.5)*d/cols);this.scene.add(side);
      }
    }
    const roof=new THREE.Mesh(new THREE.BoxGeometry(w*.88,.55,d*.88),this.mat(0x626b70,.75,.18));
    roof.position.set(x,h+.25,z);roof.castShadow=true;this.scene.add(roof);
    if(type==="tower"&&h>25){
      const unit=new THREE.Mesh(new THREE.BoxGeometry(w*.35,1.2,d*.3),this.mat(0x555e63));unit.position.set(x,h+1,z);this.scene.add(unit);
    }
    if(type==="terminal"){
      for(let i=-2;i<=2;i++){const pillar=new THREE.Mesh(new THREE.BoxGeometry(.8, h*.8,.8),this.mat(0xc4c6c1,.55));pillar.position.set(x+i*w*.16,h*.4,z+d/2+1);pillar.castShadow=true;this.scene.add(pillar)}
    }
  }
  palm(x,z){
    const trunkMat=this.mat(0x72543a,.9),leafMat=this.mat(0x315c3e,.82);
    const trunk=new THREE.Mesh(new THREE.CylinderGeometry(.22,.38,5.5,8),trunkMat);trunk.position.set(x,2.75,z);trunk.castShadow=true;this.scene.add(trunk);
    for(let i=0;i<8;i++){
      const a=i*Math.PI/4,leaf=new THREE.Mesh(new THREE.ConeGeometry(.38,4.5,5),leafMat);
      leaf.position.set(x+Math.sin(a)*1.45,5.1,z+Math.cos(a)*1.45);leaf.rotation.z=Math.cos(a)*.9;leaf.rotation.x=Math.sin(a)*.9;leaf.castShadow=true;this.scene.add(leaf);
    }
  }
  streetLight(x,z){this.loadAssetInstances("https://cdn.mint.gg/owned-artifacts/703e16a74558afc89526d022c382d0874b5f8f32187a87169b01bb7d7943376d",[[x,z,7,x<0?0:Math.PI]])}
  label(t,x,z,y){
    const c=document.createElement("canvas");c.width=512;c.height=96;const ctx=c.getContext("2d");
    ctx.fillStyle="#e8f1f2";ctx.font="bold 42px Arial";ctx.fillText(t,8,62);
    const tex=new THREE.CanvasTexture(c);const m=new THREE.Mesh(new THREE.PlaneGeometry(25,4),new THREE.MeshBasicMaterial({map:tex,transparent:true,side:THREE.DoubleSide,depthWrite:false}));
    m.position.set(x,y,z);this.scene.add(m);
  }
  cityBuildingPlacements(){
    const placements=[],xs=[-260,-180,-100,100,180,260],zs=[-280,-190,-100,100,190,280];
    let index=0;
    for(const x of xs)for(const z of zs){
      placements.push([x+(index%2?5:-4),z+(index%3?3:-5),22+(index%4)*3,(index%4)*Math.PI/2]);
      index++;
    }
    return placements;
  }
  async loadRealisticBuildings(locations){
    const assets=[
      "https://cdn.mint.gg/owned-artifacts/45dece1a5ddba598c2d931ff6c5715c9efe5457bd4642381aed5af4e02e15aed",
      "https://cdn.mint.gg/owned-artifacts/6023ae2d514a445951aad8bdb6e796e9c606302a8f38ab305e0a274d6867666a",
      "https://cdn.mint.gg/owned-artifacts/7fb990653cda8d88b941cb30e03141b28e8fd1c90cceb10ab01399bfac90972a",
      "https://cdn.mint.gg/owned-artifacts/3094f93bea5b77c8ff2e29b1de8067310a795b3e6d4f00b5cfbdd3475c5809e5",
      "https://cdn.mint.gg/owned-artifacts/b294bbcdb08936495831532c20e5e8ac2c2df669aba54d8dca862fe9159e0090"
    ];
    const batches=assets.map(()=>[]);
    locations.forEach((placement,index)=>batches[index%assets.length].push(placement));
    await Promise.all(assets.map(async(url,index)=>{
      const key="mint-building:"+url;
      let pending=this.assetCache.get(key);
      if(!pending){pending=this.assetLoader.loadAsync(url).then(gltf=>gltf.scene);this.assetCache.set(key,pending)}
      const placements=batches[index];
      const temporary=placements.map(([x,z,height])=>{
        const collider={x,z,halfX:Math.max(7,height*.34),halfZ:Math.max(7,height*.34),pending:true};
        this.colliders.push(collider);return collider;
      });
      try{
        const source=await pending;
        placements.forEach(([x,z,targetHeight,rotation=0],i)=>{
          const model=source.clone(true);model.rotation.y=rotation;
          const initial=new THREE.Box3().setFromObject(model),size=initial.getSize(new THREE.Vector3());
          const scale=targetHeight/Math.max(size.y,.001);model.scale.setScalar(scale);
          const bounds=new THREE.Box3().setFromObject(model);
          model.position.set(x-(bounds.min.x+bounds.max.x)/2,-bounds.min.y,z-(bounds.min.z+bounds.max.z)/2);
          model.traverse(node=>{if(node.isMesh){node.castShadow=true;node.receiveShadow=true;node.frustumCulled=true}});
          this.scene.add(model);if(this.mobileGraphics)this.mobileChunks.push(model);
          const box=new THREE.Box3().setFromObject(model),dimensions=box.getSize(new THREE.Vector3()),center=box.getCenter(new THREE.Vector3());
          this.colliders.push({x:center.x,z:center.z,halfX:Math.max(2,dimensions.x/2),halfZ:Math.max(2,dimensions.z/2)});
          const pendingIndex=this.colliders.indexOf(temporary[i]);if(pendingIndex>=0)this.colliders.splice(pendingIndex,1);
        });
      }catch(error){
        console.error("CC0 realistic building failed to load; no low-poly replacement will be generated.",url,error);
        temporary.forEach(c=>{const i=this.colliders.indexOf(c);if(i>=0)this.colliders.splice(i,1)});
      }
    }));
  }
  async loadLandmark(path,x,z,targetWidth){
    const url=path.startsWith("https://")?path:"https://raw.githubusercontent.com/kayquer/kit-cidade-lowpoly/main/"+path;
    // A temporary conservative footprint blocks the landmark during loading.
    const pending={x,z,halfX:targetWidth*.5,halfZ:targetWidth*.42,pending:true};
    this.colliders.push(pending);
    try{
      const gltf=await this.assetLoader.loadAsync(url),model=gltf.scene;
      const initial=new THREE.Box3().setFromObject(model),size=initial.getSize(new THREE.Vector3());
      const scale=targetWidth/Math.max(size.x,size.z,.001);
      model.scale.setScalar(scale);
      const bounds=new THREE.Box3().setFromObject(model);
      model.position.set(x,-bounds.min.y,z);
      model.traverse(node=>{if(node.isMesh){node.castShadow=true;node.receiveShadow=true;node.frustumCulled=true}});
      this.scene.add(model);if(this.mobileGraphics)this.mobileChunks.push(model);const b=new THREE.Box3().setFromObject(model),s=b.getSize(new THREE.Vector3()),c=b.getCenter(new THREE.Vector3());this.colliders.push({x:c.x,z:c.z,halfX:s.x/2,halfZ:s.z/2});
      const pendingIndex=this.colliders.indexOf(pending);if(pendingIndex>=0)this.colliders.splice(pendingIndex,1);
    }catch(error){
      console.error("CC0 city landmark failed to load ("+path+"); no substitute geometry will be generated.",error);
      const pendingIndex=this.colliders.indexOf(pending);if(pendingIndex>=0)this.colliders.splice(pendingIndex,1);
    }
  }
  resolvePosition(position,radius=.55){
    position.x=THREE.MathUtils.clamp(position.x,-870,870);position.z=THREE.MathUtils.clamp(position.z,-870,870);
    // Multiple passes prevent a push-out from one corner leaving the player inside another collider.
    for(let pass=0;pass<3;pass++){
      let changed=false;
      for(const c of this.colliders){
        const nx=THREE.MathUtils.clamp(position.x,c.x-c.halfX,c.x+c.halfX);
        const nz=THREE.MathUtils.clamp(position.z,c.z-c.halfZ,c.z+c.halfZ);
        const dx=position.x-nx,dz=position.z-nz,d2=dx*dx+dz*dz;
        if(d2>=radius*radius)continue;
        if(d2<1e-8){
          const exits=[
            {x:c.x-c.halfX-radius,z:position.z,d:Math.abs(position.x-(c.x-c.halfX-radius))},
            {x:c.x+c.halfX+radius,z:position.z,d:Math.abs(position.x-(c.x+c.halfX+radius))},
            {x:position.x,z:c.z-c.halfZ-radius,d:Math.abs(position.z-(c.z-c.halfZ-radius))},
            {x:position.x,z:c.z+c.halfZ+radius,d:Math.abs(position.z-(c.z+c.halfZ+radius))}
          ].sort((a,b)=>a.d-b.d);
          position.x=exits[0].x;position.z=exits[0].z;
        }else{
          const d=Math.sqrt(d2),push=(radius-d)/d;
          position.x+=dx*push;position.z+=dz*push;
        }
        changed=true;
      }
      if(!changed)break;
    }
    position.x=THREE.MathUtils.clamp(position.x,-870,870);position.z=THREE.MathUtils.clamp(position.z,-870,870);
    return position;
  }
  resolveVehicle(vehicle){
    const p=vehicle.group.position,oldX=p.x,oldZ=p.z;
    this.resolvePosition(p,1.65);
    for(const other of this.vehicles){
      if(other===vehicle)continue;
      const dx=p.x-other.group.position.x,dz=p.z-other.group.position.z;
      const min=2.9,d2=dx*dx+dz*dz;
      if(d2<min*min){
        const d=Math.sqrt(d2)||.0001;
        p.x=other.group.position.x+dx/d*min;
        p.z=other.group.position.z+dz/d*min;
      }
    }
    if(Math.abs(p.x-oldX)+Math.abs(p.z-oldZ)>.0001)vehicle.speed=0;
  }

  spawnAirportCar(){this.vehicles.push(new Vehicle(this.scene,new THREE.Vector3(2,0,16)))}
  isSpawnClear(x,z){
    // Keep spawned cars out of building footprints and away from existing vehicles.
    if(this.colliders.some(c=>Math.abs(x-c.x)<c.halfX+2.2&&Math.abs(z-c.z)<c.halfZ+2.8))return false;
    return this.vehicles.every(v=>Math.hypot(x-v.group.position.x,z-v.group.position.z)>6);
  }
  spawnParkedVehicle(){
    for(let attempt=0;attempt<24;attempt++){
      const x=(Math.random()-.5)*120,z=(Math.random()-.5)*120;
      if(this.isSpawnClear(x,z)){this.vehicles.push(new Vehicle(this.scene,new THREE.Vector3(x,0,z)));return true}
    }
    return false;
  }
  update(dt,focus=null){
    this.clock+=dt;this.spawnTimer+=dt;
    // Cull distant model hierarchies as a unit on mobile, reducing draw calls.
    if(this.mobileGraphics && focus){
      this.cullTimer=(this.cullTimer||0)-dt;
      if(this.cullTimer<=0){
        this.cullTimer=.25;
        for(const model of this.mobileChunks){
          const dx=model.position.x-focus.x,dz=model.position.z-focus.z;
          model.visible=dx*dx+dz*dz<220*220;
        }
      }
    }
    if(this.rain.visible){
      const positions=this.rainGeometry.attributes.position;
      const cx=focus?.x||0,cz=focus?.z||0;
      for(let i=0;i<positions.count;i+=2){
        let x=positions.getX(i),y=positions.getY(i)-dt*30,z=positions.getZ(i);
        if(y<.5){y=18+Math.random()*9;x=(Math.random()-.5)*52;z=(Math.random()-.5)*52}
        positions.setXYZ(i,x,y,z);positions.setXYZ(i+1,x,y-.9,z);
      }
      positions.needsUpdate=true;this.rain.position.set(cx,0,cz);
    }
    if(this.spawnTimer>=300){this.spawnTimer=0;if(this.vehicles.length<(this.mobileGraphics?3:12))this.spawnParkedVehicle()}
  }
}