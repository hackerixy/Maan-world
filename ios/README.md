# Native MaanWorld

Native iOS game built with SwiftUI + SceneKit. The browser version remains separate.

## World and visual systems
- Expanded 520 m city footprint with a multi-road grid, sidewalks, curbs, lane dividers and zebra crossings.
- 36 imported building instances plus airport, hospital, police station and gas station landmarks.
- 2K Poly Haven PBR surfaces and a bundled CC0 urban HDRI for offline image-based lighting.
- Day, sunset and night lighting presets, saved between launches.
- Live traffic vehicles on the main avenue, parked-car dressing, traffic lights, bus stops, hydrants and street props.
- Cached/preloaded GLB assets; installed gameplay does not require network access to load the world.

## Controls and gameplay
- Landscape touch joystick, camera look, first/third-person camera, jump and enter/exit vehicle.
- Low / High / Ultra graphics presets.
- Live city traffic can be toggled in Graphics settings.
- Day / Sunset / Night can be selected in Graphics settings.

## Asset policy
Use only verifiable CC0 or free commercial-use assets. Do not add paid packs, unlicensed models, placeholders or AI-generated stand-ins. New human-authored Poly Haven resources and their license URLs are documented in ASSET_LICENSES.md.

## Build
Open GitHub Actions → Native iOS unsigned IPA. The workflow downloads and bundles assets before generating the Xcode project, then builds without code signing and uploads MaanWorld-unsigned-IPA.

The unsigned IPA still requires signing/sideloading. A successful CI build does not replace real-device visual, performance, animation or crash testing.
