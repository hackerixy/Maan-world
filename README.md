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

The renderer uses Three.js physically based materials, tone mapping, fog and configurable directional shadows. The airport, hospital and fuel-station landmarks load as external glTF/GLB models from the **Low Poly City Kit by Kayque Rotondo (CC0 1.0)**. The main boulevard also loads a realistic textured four-storey building model and the starter vehicle loads a realistic textured sedan model from Mint (both CC0 1.0). The game falls back to procedural landmark geometry if those files cannot be reached. The player currently uses a built-in fallback character and attempts to load the Three.js Soldier GLB model.

- Asset source: [Low Poly City Kit](https://github.com/kayquer/kit-cidade-lowpoly)
- License: [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) — commercial use and modification permitted; attribution optional.
- Realistic assets: [Realistic City Building](https://mint.gg/free-3d-models/realistic-city-building) and [Realistic Modern Car](https://mint.gg/free-3d-models/realistic-modern-car), both CC0 1.0 with embedded textures. They load from Mint CDN at runtime; fallback geometry remains if the CDN is unavailable.
- The wider skyline remains procedural and stylized. Full photorealistic Doha-scale coverage, offline-bundled models, detailed interiors, and vehicle audio remain future work.
