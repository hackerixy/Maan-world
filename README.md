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

The renderer uses physically based Three.js materials, tone mapping, fog and directional shadows. No third-party models, HDRI, textures or audio are bundled yet. Production quality will require licensed PBR environment textures, vehicle/building models, decals, and audio assets.
