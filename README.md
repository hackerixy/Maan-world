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
- `src/world.js` — procedural airport district, roads, buildings, lighting and timed vehicle spawning
- `src/vehicle.js` — vehicle entity and initial driving/ignition state
- `src/settings.js` — persisted settings and settings UI
- `styles.css` — menu, settings and in-game HUD

## Current prototype controls

On foot: WASD move, Shift sprint, Space jump, C crouch, E enter/exit nearby vehicle, V camera, Esc pause.

Vehicle: F ignition, WASD throttle/steer, Space brake, G automatic/manual selector, 1=P, 2=R, 3=N, 4=D, L headlights, H hazards, B hood, N trunk.

## Scope and limitations

This is the initial playable foundation, not the complete feature set. The world is procedurally blocked out with primitive geometry; it does not yet contain production-grade vehicle physics, detailed airport/interiors, functional fuel pumps/store/car wash, AI pedestrians/traffic, minimap/GPS, multiplayer networking, damage, or external art/audio. The five-minute spawner is a prototype and currently adds parked vehicles within a small radius. These systems are intentionally separated for subsequent implementation.

## Art direction and assets

The game is transitioning to a real-asset-only pipeline. Existing imported GLB models are loaded as source assets; if a model fails to load, the game now reports the failure instead of silently substituting a procedural stand-in. Procedural world geometry elsewhere is legacy content and is not represented as licensed third-party art; it remains scheduled for replacement with verified assets.

See [`ASSET_LICENSES.md`](ASSET_LICENSES.md) for the per-asset source, creator, license, format and integration notes. Only assets with a verified CC0 or free commercial-use license may be added. Preserve embedded PBR textures and any supplied LOD/collision data during future imports.
