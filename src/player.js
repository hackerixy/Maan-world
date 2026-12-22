import * as THREE from "three";

/**
 * Self-contained player model.
 * All front-facing details are authored on local +Z, so there is no
 * third-party GLB axis ambiguity and no asynchronous model swap.
 */
export class PlayerAvatar {
  constructor(scene) {
    this.root = new THREE.Group();
    this.root.position.set(0, 0, 20);
    scene.add(this.root);
    this.walkTime = 0;
    this.makeCharacter();
  }

  makeCharacter() {
    const mat = (color, roughness = .78, metalness = 0) =>
      new THREE.MeshStandardMaterial({ color, roughness, metalness });
    const skin = mat(0xc88f6b);
    const hair = mat(0x24201e);
    const jacket = mat(0x294d66);
    const jacketLight = mat(0x3e6d88);
    const pants = mat(0x252d39);
    const boots = mat(0x171c22);
    const trim = mat(0xd3a85c, .48, .18);
    const white = mat(0xf1eee6, .42);
    const iris = mat(0x263c48, .35);
    const dark = mat(0x171719);

    this.model = new THREE.Group();
    this.root.add(this.model);

    const mesh = (geometry, material, parent, pos, scale, rot) => {
      const m = new THREE.Mesh(geometry, material);
      if (pos) m.position.set(...pos);
      if (scale) m.scale.set(...scale);
      if (rot) m.rotation.set(...rot);
      m.castShadow = true;
      m.receiveShadow = true;
      parent.add(m);
      return m;
    };
    const sphere = (r, material, parent, pos, scale) =>
      mesh(new THREE.SphereGeometry(r, 18, 14), material, parent, pos, scale);
    const capsule = (radius, length, material, parent, pos) =>
      mesh(new THREE.CapsuleGeometry(radius, length, 6, 12), material, parent, pos);

    // Boots and articulated legs.
    this.legs = [];
    for (const x of [-.14, .14]) {
      const hip = new THREE.Group();
      hip.position.set(x, .88, 0);
      this.model.add(hip);
      capsule(.105, .48, pants, hip, [0, -.28, 0]);
      mesh(new THREE.BoxGeometry(.22, .15, .38), boots, hip, [0, -.58, .075]);
      mesh(new THREE.BoxGeometry(.225, .035, .12), trim, hip, [0, -.49, .22]);
      this.legs.push(hip);
    }

    // Torso, layered jacket, collar, belt and front zipper.
    capsule(.275, .48, jacket, this.model, [0, 1.28, 0]);
    mesh(new THREE.BoxGeometry(.48, .22, .31), jacketLight, this.model, [0, 1.31, .015]);
    mesh(new THREE.BoxGeometry(.045, .52, .018), trim, this.model, [0, 1.27, .157]);
    mesh(new THREE.BoxGeometry(.48, .09, .3), pants, this.model, [0, .94, 0]);
    mesh(new THREE.BoxGeometry(.13, .075, .035), trim, this.model, [0, .94, .17]);
    mesh(new THREE.BoxGeometry(.24, .1, .22), jacket, this.model, [0, 1.61, 0]);

    // Neck and head.
    capsule(.09, .13, skin, this.model, [0, 1.68, 0]);
    sphere(.19, skin, this.model, [0, 1.91, 0], [1, 1.12, .88]);
    // Hair cap and rear hair volume.
    sphere(.195, hair, this.model, [0, 2.015, -.012], [1.02, .57, .94]);
    mesh(new THREE.BoxGeometry(.3, .09, .07), hair, this.model, [0, 1.99, .16]);
    // Face is explicitly on +Z: two eyes, brows, nose and mouth.
    for (const x of [-.072, .072]) {
      sphere(.026, white, this.model, [x, 1.93, .158], [1, 1, .48]);
      sphere(.014, iris, this.model, [x, 1.929, .172], [1, 1, .5]);
      sphere(.008, dark, this.model, [x, 1.929, .179], [1, 1, .5]);
      mesh(new THREE.BoxGeometry(.055, .012, .018), hair, this.model, [x, 1.978, .155], null, [0, 0, x < 0 ? .12 : -.12]);
    }
    sphere(.025, skin, this.model, [0, 1.88, .18], [.7, .8, .8]);
    mesh(new THREE.BoxGeometry(.075, .012, .012), dark, this.model, [0, 1.835, .164]);

    // Shoulder pads and swinging arms.
    this.arms = [];
    for (const side of [-1, 1]) {
      const arm = new THREE.Group();
      arm.position.set(side * .34, 1.48, 0);
      this.model.add(arm);
      sphere(.13, jacketLight, arm, [0, -.035, 0], [1, 1.05, 1]);
      capsule(.085, .29, jacket, arm, [0, -.22, 0]);
      capsule(.07, .22, skin, arm, [0, -.48, .012]);
      sphere(.075, skin, arm, [0, -.61, .025], [1, .9, .8]);
      mesh(new THREE.BoxGeometry(.17, .07, .17), trim, arm, [0, -.085, .015]);
      this.arms.push(arm);
    }

    // A small bright chest patch makes the front unmistakable at game distance.
    mesh(new THREE.BoxGeometry(.11, .075, .025), trim, this.model, [.16, 1.43, .16]);
    this.model.traverse(o => {
      if (o.isMesh) {
        o.castShadow = true;
        o.receiveShadow = true;
      }
    });
  }

  update(dt, position, yaw, moving, sprinting, crouching = false) {
    this.root.position.copy(position);
    this.root.rotation.y = yaw;

    if (moving) this.walkTime += dt * (sprinting ? 13 : 9);
    const swing = moving ? Math.sin(this.walkTime) * (sprinting ? .72 : .48) : 0;
    const counter = moving ? Math.sin(this.walkTime + Math.PI) * (sprinting ? .72 : .48) : 0;
    this.legs[0].rotation.x = swing;
    this.legs[1].rotation.x = counter;
    this.arms[0].rotation.x = counter * .72;
    this.arms[1].rotation.x = swing * .72;
    this.model.scale.y = crouching ? .76 : 1;\n    this.model.position.y = crouching ? -.12 : (moving ? Math.abs(Math.sin(this.walkTime * 2)) * .025 : 0);
  }
}
