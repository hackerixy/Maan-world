# MaanWorld asset license register

Last reviewed: 2026-12-22

Only assets with a verified CC0 or free commercial-use license may be integrated. No paid packs, placeholder models, or AI-generated stand-ins are permitted.

## Integrated assets

| Asset | Creator / source | File / runtime URL | License evidence | Format / notes |
|---|---|---|---|---|
| Airport terminal | Kayque Rotondo, [Low Poly City Kit](https://github.com/kayquer/kit-cidade-lowpoly) | [models/transporte/aeroporto.glb](https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/transporte/aeroporto.glb) | [Repository LICENSE](https://github.com/kayquer/kit-cidade-lowpoly/blob/main/LICENSE) — CC0 1.0 Universal | GLB; imported by `src/world.js`; source asset includes its authored mesh/material data. |
| Hospital | Kayque Rotondo, [Low Poly City Kit](https://github.com/kayquer/kit-cidade-lowpoly) | [models/publicos/hospital.glb](https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/publicos/hospital.glb) | [Repository LICENSE](https://github.com/kayquer/kit-cidade-lowpoly/blob/main/LICENSE) — CC0 1.0 Universal | GLB; imported by `src/world.js`. |
| Fuel station | Kayque Rotondo, [Low Poly City Kit](https://github.com/kayquer/kit-cidade-lowpoly) | [models/comercial/posto_combustivel.glb](https://github.com/kayquer/kit-cidade-lowpoly/blob/main/models/comercial/posto_combustivel.glb) | [Repository LICENSE](https://github.com/kayquer/kit-cidade-lowpoly/blob/main/LICENSE) — CC0 1.0 Universal | GLB; imported by `src/world.js`. |
| Realistic city building | Mint, [Realistic City Building](https://mint.gg/free-3d-models/realistic-city-building) | `https://cdn.mint.gg/owned-artifacts/45dece1a5ddba598c2d931ff6c5715c9efe5457bd4642381aed5af4e02e15aed` | [Model page](https://mint.gg/free-3d-models/realistic-city-building) — CC0 1.0 Universal | GLB with embedded textures; instantiated for the boulevard buildings by `src/world.js`. |
| Realistic modern sedan | Mint, [Realistic Modern Car](https://mint.gg/free-3d-models/realistic-modern-car) | `https://cdn.mint.gg/owned-artifacts/a60a5a2cef62fb81063937cdadca51d8dce06bd6f2336c466f22bbfd9282a922` | [Model page](https://mint.gg/free-3d-models/realistic-modern-car) — CC0 1.0 Universal | GLB; 19,326 triangles, 1 mesh, 1 material, 3 embedded textures; imported by `src/vehicle.js`. |

## Newly integrated city assets — Low Poly City Kit

All assets below are authored GLB models from Kayque Rotondo's [Low Poly City Kit](https://github.com/kayquer/kit-cidade-lowpoly). The repository's [LICENSE](https://github.com/kayquer/kit-cidade-lowpoly/blob/main/LICENSE) explicitly applies **CC0 1.0 Universal**, including commercial use. Each listed GLB is loaded from the repository's raw asset path by `src/world.js`.

| Asset(s) | Source GLB path(s) | In-game use |
|---|---|---|
| Police station | `models/publicos/policia.glb` | Replaces the former procedural police HQ building. |
| Detached homes, terrace homes, apartment buildings and high-rise | `models/residencial/casa_alto_padrao.glb`, `casa_media.glb`, `casa_terraco.glb`, `predio_apartamentos.glb`, `predio_alto.glb` | Real residential blocks around the city. |
| Hotel, corner shop, market and restaurant | `models/comercial/hotel.glb`, `loja_esquina.glb`, `mercado.glb`, `restaurante.glb` | Real commercial district buildings. |
| Buriti palms, yellow ipe trees and shrubs | `models/vegetacao/buriti.glb`, `ipe_amarelo.glb`, `arbustos.glb` | Real vegetation replacing procedural palm/tree stand-ins. |
| Street lamps and traffic signals | `models/mobiliario/poste_luz.glb`, `semaforo.glb` | Imported street furniture at road edges and junctions. |
| Park benches, bins and fire hydrants | `models/mobiliario/banco_praca.glb`, `lixeira.glb`, `hidrante.glb` | Real street-level props. |

The imported kit models are used as GLB source assets with their authored mesh/material data. The game adds runtime collision bounds around placed static models; these are game-authored collision proxies, not a claim that the source GLBs contain collision meshes. Source LODs/collision meshes are preserved when supplied; no LOD or source collision data is claimed for assets that do not include them.

## Integration rules

- Keep source attribution and license evidence here for every imported asset.
- Preserve embedded PBR maps/materials; do not replace them with flat-color stand-ins.
- Preserve source LODs, collision meshes, skeletons, and animation clips when present. Do not claim these are included when the source model does not provide them.
- Generate collision proxies only when required by the game, and document them as game-authored collision data rather than source asset content.
- If an asset fails to download or parse, report it and leave that asset unavailable. Do not silently swap in procedural or AI-generated substitute geometry.
- Review the exact asset page/license before adding any new model, texture, audio, or animation.

## High-resolution PBR surface materials — Poly Haven

The following photographed PBR texture sets are loaded at runtime through Poly Haven's public asset CDN. Poly Haven states that its assets are CC0 and may be used for any purpose, including commercial work. Each source asset page identifies its CC0 license. Runtime resolution is 2K on narrow/mobile screens and 4K on larger screens; the diffuse, OpenGL normal, and roughness maps are used together.

| Surface | Poly Haven asset | In-game use | License evidence |
|---|---|---|---|
| Natural grass / soil | [Grass Ground](https://polyhaven.com/a/grass_ground) — `grass_ground` | Large terrain plane | CC0 on asset page; [Poly Haven license](https://polyhaven.com/license) |
| Weathered asphalt | [Asphalt 02](https://polyhaven.com/a/asphalt_02) — `asphalt_02` | Main road surfaces | CC0 on asset page; [Poly Haven license](https://polyhaven.com/license) |
| Concrete paving | [Concrete Pavement 02](https://polyhaven.com/a/concrete_pavement_02) — `concrete_pavement_02` | Sidewalks | CC0 on asset page; [Poly Haven license](https://polyhaven.com/license) |

These are genuine scanned PBR material maps, not generated canvas noise or flat-color substitutes. The browser loads diffuse, normal, and roughness maps and applies repeat tiling to the world surfaces. If a remote map fails, the failure is logged; no generated texture replacement is created.

## Realistic city architecture — Mint CC0 models

These are separate, realistic, textured GLB assets from Mint's original library. Each model page explicitly states CC0 1.0 Universal, free commercial use, and no attribution requirement. The GLBs embed their own three texture maps. The city streams five model sources and places 36 realistic building instances; no low-poly building substitute is generated if a model fails.

| Model | Source page | Runtime GLB | Published detail |
|---|---|---|---|
| Realistic City Building | [Mint model page](https://mint.gg/free-3d-models/realistic-city-building) | `https://cdn.mint.gg/owned-artifacts/45dece1a5ddba598c2d931ff6c5715c9efe5457bd4642381aed5af4e02e15aed` | 19,750 triangles; embedded textures; CC0 1.0 |
| Modern Apartment Building | [Mint model page](https://mint.gg/free-3d-models/modern-apartment-building) | `https://cdn.mint.gg/owned-artifacts/6023ae2d514a445951aad8bdb6e796e9c606302a8f38ab305e0a274d6867666a` | 19,016 triangles; 3 embedded textures; CC0 1.0 |
| Apartment Tower Block | [Mint model page](https://mint.gg/free-3d-models/apartment-tower-block) | `https://cdn.mint.gg/owned-artifacts/7fb990653cda8d88b941cb30e03141b28e8fd1c90cceb10ab01399bfac90972a` | 19,944 triangles; 3 embedded textures; CC0 1.0 |
| Modern Commercial Building | [Mint model page](https://mint.gg/free-3d-models/modern-commercial-building) | `https://cdn.mint.gg/owned-artifacts/3094f93bea5b77c8ff2e29b1de8067310a795b3e6d4f00b5cfbdd3475c5809e5` | 19,450 triangles; 3 embedded textures; CC0 1.0 |
| Glass Office Building | [Mint model page](https://mint.gg/free-3d-models/glass-office-building) | `https://cdn.mint.gg/owned-artifacts/b294bbcdb08936495831532c20e5e8ac2c2df669aba54d8dca862fe9159e0090` | 18,558 triangles; 3 embedded textures; CC0 1.0 |

The city scales each building uniformly by its authored height, preserves embedded model materials/textures, and creates game-authored footprint collision proxies. The source assets are static; no source LODs or collision meshes are claimed.

## Realistic playable human character — Innerscene / MakeHuman

| Asset | Source page | Runtime GLB | License / use |
|---|---|---|---|
| Sam — Idle Standing | [Innerscene model page](https://www.innerscene.com/tools/library/3d-parts/idle-standing-sam-3d-person-animated-1f9f1217) | `https://www.innerscene.com/api/library/idle-standing-sam-3d-person-animated-1f9f1217/download` | CC0; 20.1 MB; textured skinned human with rig and 6-second idle loop |
| Sam — Relaxed Walk | [Innerscene model page](https://www.innerscene.com/tools/library/3d-parts/relaxed-walk-sam-3d-person-animated-732f1206) | `https://www.innerscene.com/api/library/relaxed-walk-sam-3d-person-animated-732f1206/download` | CC0; 20.0 MB; matching Sam rig with a 2-second relaxed walk loop |

Both characters are adapted from MakeHuman/MPFB CC0 body, rig and skin assets and released under CC0. The idle character is loaded first; the run animation GLB is requested only when the player begins moving, and its animation clip is applied to the loaded Sam rig. The old primitive capsule/sphere player model is removed; no procedural human substitute is shown if the real character asset fails to load.

## Realistic city vegetation — Mint CC0 models

| Asset | Source page | Runtime GLB | Published detail |
|---|---|---|---|
| Palm Tree | [Mint model page](https://mint.gg/free-3d-models/palm-tree) | `https://cdn.mint.gg/owned-artifacts/0a2d550bda23727dbfe230ea8859ae7fe8587d850e653f1fe4bcbc9f9b60f25f` | 19,100 triangles; 3 embedded textures; CC0 1.0 |
| Eucalyptus Tree | [Mint model page](https://mint.gg/free-3d-models/eucalyptus-tree) | `https://cdn.mint.gg/owned-artifacts/0c9c1675458a26903928c8f747cae7e6d2fad0590261fd522e08ad9da140c621` | 18,598 triangles; 3 embedded textures; CC0 1.0 |

Both models are loaded as real textured GLBs in place of the former low-poly palm and flowering-tree stand-ins. Each source page states CC0 1.0 and permits commercial use.

## Realistic emergency and transport landmarks — Mint CC0 models

| Landmark | Source page | Runtime GLB | Published detail |
|---|---|---|---|
| Airport Terminal Building | [Mint model page](https://mint.gg/free-3d-models/airport-terminal-building) | `https://cdn.mint.gg/owned-artifacts/3ff748b22f7e8c63afecdd97421bcf81c8d9490cd3100fcbd8b06037a730db85` | 18,626 triangles; 3 embedded textures; CC0 1.0 |
| Hospital Building | [Mint model page](https://mint.gg/free-3d-models/hospital-building) | `https://cdn.mint.gg/owned-artifacts/7145cfefcea5448e0b982084d66776ac8f4704b14d091b013fff5e789a679ba0` | 19,690 triangles; 3 embedded textures; CC0 1.0 |
| Police Station Building | [Mint model page](https://mint.gg/free-3d-models/police-station-building) | `https://cdn.mint.gg/owned-artifacts/3735a255e18f9a2669aca3b3db7bb6106250d1cbd14f56e8cbba2e0f1312b41f` | 19,730 triangles; 3 embedded textures; CC0 1.0 |
| Modern Gas Station | [Mint model page](https://mint.gg/free-3d-models/modern-gas-station) | `https://cdn.mint.gg/owned-artifacts/b038f6909c7d0a9c761937167ff3cd48758f686fc6b5ae8f3b20be8856f6ca85` | 19,902 triangles; 3 embedded textures; CC0 1.0 |

Each model page states CC0 1.0, free commercial use and no attribution requirement. These four realistic landmark GLBs replace the former low-poly kit versions at the airport, hospital, police HQ and fuel station.

## Realistic street furniture and traffic props — Mint / Poly Haven CC0

| Asset | Source page | Runtime GLB | Published detail |
|---|---|---|---|
| Modern LED Street Light | [Mint model page](https://mint.gg/free-3d-models/modern-led-street-light) | `https://cdn.mint.gg/owned-artifacts/703e16a74558afc89526d022c382d0874b5f8f32187a87169b01bb7d7943376d` | 19,498 triangles; 3 textures; CC0 1.0 |
| Three Lamp Traffic Light | [Mint model page](https://mint.gg/free-3d-models/three-lamp-traffic-light) | `https://cdn.mint.gg/owned-artifacts/2dcada134240a1f62ace0fb69f7ab27b3aed9dde77cdc9d6d7a33939144a94f8` | 19,624 triangles; 3 textures; CC0 1.0 |
| Park Bench | [Mint model page](https://mint.gg/free-3d-models/park-bench) | `https://cdn.mint.gg/owned-artifacts/db6cd3212320e0353314eba727b5c4790ab1c3d92e00ccc735545bc4fb08f068` | 19,578 triangles; 3 textures; CC0 1.0 |
| Wheeled Trash Bin | [Mint model page](https://mint.gg/free-3d-models/wheeled-trash-bin) | `https://cdn.mint.gg/owned-artifacts/58b6c3b4ff924d9a81b4281f121d35411f8fa67ef6aac4f4d21b07f13bdaa461` | 19,186 triangles; 3 textures; CC0 1.0 |
| Street Fire Hydrant | [Mint model page](https://mint.gg/free-3d-models/street-fire-hydrant) | `https://mint.gg/examples/library-imports/street-fire-hydrant.glb` | 19,494 triangles; 3 textures; CC0 1.0; original Poly Haven asset |

All five pages/source records state CC0 1.0 and commercial use. These replace the previous low-poly kit streetlights, traffic signals, benches, bins and hydrants in the city placements.
