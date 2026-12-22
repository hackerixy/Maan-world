# Native MaanWorld
Experimental native iOS port using SwiftUI and SceneKit. The browser version remains separate.
This first playable prototype includes a small test city, touch movement, camera switching, jumping and vehicle interaction. Geometry is temporary test geometry, not the licensed realistic asset set. Native runtime and device stability require testing.
Build via Actions → Native iOS unsigned IPA. Download the artifact, extract it and sideload the unsigned IPA using your signing method.


## Native iOS bundle integration

The native iOS workflow downloads the licensed Mint GLB models and Poly Haven 1K PBR maps listed above into `ios/Resources` at build time. They are embedded in the IPA for offline use; the native game uses GLTFSceneKit to import the original GLB mesh/material content. The asset source files are not replaced with generated meshes or placeholder textures.