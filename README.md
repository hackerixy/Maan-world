# MaanWorld

A modular browser-based 3D driving and exploration prototype built with Three.js and Vite.

## Run locally

- Install Node.js 20+
- Run `npm install`
- Run `npm run dev`
- Open the local URL printed by Vite
- Production build: `npm run build`

## Architecture

- `src/main.js` — application lifecycle, input, camera, HUD and frame loop
- `src/world.js` — imported CC0 city architecture, PBR terrain/roads/sidewalks, lighting and timed vehicle spawning
- `src/vehicle.js` — vehicle entity and initial driving/ignition state
- `src/settings.js` — persisted settings and settings UI
- `styles.css` — menu, settings and in-game HUD

## Current prototype controls

On foot: WASD move, Shift sprint, Space jump, C crouch, E enter/exit nearby vehicle, V camera, Esc pause.

Vehicle: F ignition, WASD throttle/steer, Space brake, G automatic/manual selector, 1=P, 2=R, 3=N, 4=D, L headlights, H hazards, B hood, N trunk.

## Scope and limitations

This is the initial playable foundation, not the complete feature set. The world now streams realistic CC0 building GLBs and scanned PBR ground/road/sidewalk materials. Roads, curbs, some small props and gameplay collision proxies still use game-authored geometry. It does not yet contain production-grade vehicle physics, detailed interiors, functional fuel pumps/store/car wash, AI pedestrians/traffic, multiplayer networking, or damage. The five-minute spawner is a prototype and currently adds parked vehicles within a small radius. These systems are intentionally separated for subsequent implementation.

## Art direction and assets

The game is transitioning to a real-asset-only pipeline. The city uses five realistic Mint CC0 building models (approximately 18.5k–19.9k triangles each) across 36 building placements, plus realistic textured CC0 palm and eucalyptus trees, airport terminal, hospital, police station and fuel station, plus realistic street lights, traffic signals, benches, bins and hydrants. The playable character is a textured, rigged CC0 human from Innerscene/MakeHuman with an idle loop and a lazily loaded relaxed walk cycle. Existing CC0 city-kit landmarks and street props remain imported GLBs. If an external model fails to load, the game reports the failure instead of silently substituting a procedural stand-in. Roads, curbs and collision proxies are game-authored geometry; they are not misrepresented as third-party models.

See [`ASSET_LICENSES.md`](ASSET_LICENSES.md) for the per-asset source, creator, license, format and integration notes. Only assets with a verified CC0 or free commercial-use license may be added. Preserve embedded PBR textures and any supplied LOD/collision data during future imports.
