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

## Integration rules

- Keep source attribution and license evidence here for every imported asset.
- Preserve embedded PBR maps/materials; do not replace them with flat-color stand-ins.
- Preserve source LODs, collision meshes, skeletons, and animation clips when present. Do not claim these are included when the source model does not provide them.
- Generate collision proxies only when required by the game, and document them as game-authored collision data rather than source asset content.
- If an asset fails to download or parse, report it and leave that asset unavailable. Do not silently swap in procedural or AI-generated substitute geometry.
- Review the exact asset page/license before adding any new model, texture, audio, or animation.
