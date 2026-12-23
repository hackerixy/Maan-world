# MaanWorld asset register

## Native iOS world

The native build bundles required world resources before compilation. The installed app does not stream required models or textures at runtime; its world resources are available offline.

### Existing imported model set
- City buildings, apartment towers, glass office, airport terminal, hospital, police station, gas station, palm/eucalyptus trees, modern sedan, street lights, benches and bins are imported 3D models. Their individual Mint source licenses are still unverified; these assets are not cleared for a verified-only release until replaced or documented.
- Sam idle character — Innerscene, adapted from MakeHuman/MPFB CC0 assets, CC0: https://www.innerscene.com/tools/library/3d-parts/idle-standing-sam-3d-person-animated-1f9f1217
- Sam relaxed-walk character — Innerscene, adapted from MakeHuman/MPFB CC0 assets, CC0: https://www.innerscene.com/tools/library/3d-parts/relaxed-walk-sam-3d-person-animated-732f1206
- GLTFSceneKit importer (MIT): https://github.com/magicien/GLTFSceneKit

### Human-authored CC0 environment resources
- Urban Street 02 HDRI, Poly Haven — CC0 1.0: https://polyhaven.com/a/urban_street_02
- Grass Ground, Poly Haven — CC0 1.0: https://polyhaven.com/a/grass_ground
- Asphalt 02, Poly Haven — CC0 1.0: https://polyhaven.com/a/asphalt_02
- Concrete Pavement 02, Poly Haven — CC0 1.0: https://polyhaven.com/a/concrete_pavement_02
- Poly Haven asset license: https://polyhaven.com/en/license

### Legacy asset provenance status
- The existing Mint owned-artifacts building/vehicle/prop downloads and Innerscene Sam character downloads are retained from the earlier project state.
- The repository currently does not contain individual license evidence for those legacy downloads. They are real imported model files, but they are **not marked as independently verified CC0/free-commercial assets** in this register.
- Do not add more assets from those sources until their specific usage terms are confirmed. A complete verified-only asset set requires auditing or replacing any legacy item whose license cannot be established.

### Asset policy
- Only add assets with a verifiable CC0 or free commercial-use license.
- Prefer human-authored Poly Haven, ambientCG, Kenney, Fab/Unreal free samples and CC0 Sketchfab assets.
- Do not add paid packs, unlicensed downloads, placeholders or AI-generated stand-in models.
- Keep source and license URLs beside every new asset.
- Native surfaces use 1K PBR maps and a bundled CC0 urban HDRI. Import failures are logged; no substitute meshes are silently created.

## Build
Run the Native iOS unsigned IPA workflow. The IPA is unsigned and must be signed/sideloaded separately. CI success confirms compilation and packaging only; visual quality, frame rate and crash stability still require real-device testing.

### Additional Poly Haven CC0 3D models (native industrial district)
- Barrel 01 — Jorge Camacho, Poly Haven, CC0 1.0: https://polyhaven.com/a/Barrel_01
- Barrel 02 — Jorge Camacho, Poly Haven, CC0 1.0: https://polyhaven.com/a/Barrel_02
- Wooden Crate 01 — James Ray Cock, Poly Haven, CC0 1.0: https://polyhaven.com/a/wooden_crate_01
- Wooden Crate 02 — James Ray Cock, Poly Haven, CC0 1.0: https://polyhaven.com/a/wooden_crate_02
- Modular Chainlink Fence — James Ray Cock and Amal Kumar, Poly Haven, CC0 1.0: https://polyhaven.com/a/modular_chainlink_fence
- Plastic Crate 01 — Poly Haven, CC0 1.0: https://polyhaven.com/a/plastic_crate_01
- Plastic Crate 02 — Poly Haven, CC0 1.0: https://polyhaven.com/a/plastic_crate_02
- These models are fetched from the official Poly Haven API in glTF 1K format. The workflow downloads each model's declared dependencies and verifies their MD5 hashes before packaging.
- Poly Haven API terms and attribution guidance: https://polyhaven.com/our-api
