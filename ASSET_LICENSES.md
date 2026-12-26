# MaanWorld asset register

## Native iOS world

The native build bundles required world resources before compilation. The installed app does not stream required models or textures at runtime; its world resources are available offline.

### Existing imported model set
- City buildings, apartment towers, glass office, airport terminal, hospital, police station, gas station, palm/eucalyptus trees, modern sedan, street lights, benches and bins are imported 3D models. Their individual Mint source licenses are still unverified; these assets are not cleared for a verified-only release until replaced or documented.
- Casual Walker player character — tevy, CC0 1.0: https://tevy.dev/models/casual-walker. The pinned LOD0 GLB used by the native app is https://tevy.dev/models/casual-walker/v1/lod0.glb. Published metadata identifies a rigged 56-bone humanoid, idle/walk/wave/look-around clips, three LODs, 1.79 m height, ground origin and +Z forward direction. Verify the downloaded file SHA-256 against https://tevy.dev/models/casual-walker.json before accepting a package.
- GLTFSceneKit importer (MIT): https://github.com/magicien/GLTFSceneKit

### Human-authored CC0 environment resources
- Urban Street 02 HDRI, Poly Haven — CC0 1.0: https://polyhaven.com/a/urban_street_02
- Grass Ground, Poly Haven — CC0 1.0: https://polyhaven.com/a/grass_ground
- Asphalt 02, Poly Haven — CC0 1.0: https://polyhaven.com/a/asphalt_02
- Concrete Pavement 02, Poly Haven — CC0 1.0: https://polyhaven.com/a/concrete_pavement_02
- Poly Haven asset license: https://polyhaven.com/en/license

### Verified Mint CC0 model downloads
The following existing `cdn.mint.gg/owned-artifacts` URLs were matched to their published Mint model pages, which identify the exact GLB as realistic and CC0 1.0:
- City building: https://mint.gg/free-3d-models/realistic-city-building
- Modern apartment: https://mint.gg/free-3d-models/modern-apartment-building
- Apartment tower: https://mint.gg/free-3d-models/apartment-tower-block
- Commercial building: https://mint.gg/free-3d-models/modern-commercial-building
- Glass office: https://mint.gg/free-3d-models/glass-office-building
- City hall: https://mint.gg/free-3d-models/city-hall-building
- Brick apartment: https://mint.gg/hi/free-3d-models/brick-apartment-building
- Airport terminal: https://mint.gg/free-3d-models/airport-terminal-building
- Hospital: https://mint.gg/free-3d-models/hospital-building
- Police station: https://mint.gg/pt/modelos-3d-gratis/delegacia-de-policia
- Gas station: https://mint.gg/free-3d-models/modern-gas-station
- Palm tree: https://mint.gg/free-3d-models/palm-tree
- Eucalyptus tree: https://mint.gg/free-3d-models/eucalyptus-tree
- Modern sedan: https://mint.gg/fr/modeles-3d-gratuits/voiture-moderne-realiste
- Wheeled trash bin: https://mint.gg/hi/free-3d-models/wheeled-trash-bin
- Park bench: https://mint.gg/fi/ilmaiset-3d-mallit/puistonpenkki
- Street-light asset: https://mint.gg/free-3d-models/collection/street-lights-and-traffic-signals/realistic (all assets in this collection are CC0 1.0).
- Mint's CC0 terms: https://mint.gg/free-3d-models/collection/urban-street-and-city-assets/realistic

These are not AI-generated stand-ins: each listed download is a published GLB asset with a CC0 1.0 grant.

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
