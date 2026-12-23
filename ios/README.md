# Native MaanWorld

Native iOS game built with SwiftUI + SceneKit. The browser version remains separate.

## World and visual systems
- Expanded 1,000 m × 1,000 m explorable world with a multi-road grid, sidewalks, curbs, lane dividers and zebra crossings.
- Sixteen named destinations with an in-game district travel menu: Central Plaza, Airport District, Medical Quarter, Civic Centre, South Market, North Heights, West Parklands, East Business Park, Industrial Quarter, Southwest Outskirts, University Campus, Old Town, Technology Park, Lakeside Park, Harbourfront and Coastal Resort.
- Expanded landmark clusters for Old Town, Technology Park, Harbourfront and Coastal Resort, plus a Lakeside Park promenade with imported trees and benches.
- 36 imported building instances plus airport, hospital, police station and gas station landmarks.
- 1K Poly Haven PBR ground, asphalt and pavement textures; procedural sky and day/sunset/night lighting work offline.
- Day, sunset and night lighting presets, saved between launches.
- Live traffic vehicles on the main avenue, parked-car dressing, traffic lights, bus stops, hydrants and street props.
- Cached/preloaded imported GLB/glTF assets; installed gameplay does not require network access to load the world.
- Additional human-authored Poly Haven CC0 barrels and crates, downloaded with dependencies and checksum verification. Poly Haven is credited in the location UI.

## Controls and gameplay
- Landscape touch joystick, camera look, first/third-person camera, jump, sprint and enter/exit vehicle.
- District discovery is triggered by physically exploring each neighbourhood on foot or in a vehicle; discovered districts and the last destination persist between launches.
- Low / High / Ultra graphics presets.
- Live city traffic can be toggled in Graphics settings.
- Day / Sunset / Night can be selected in Graphics settings.

## Asset policy
Use only verifiable CC0 or free commercial-use assets. Do not add paid packs, unlicensed models, placeholders or AI-generated stand-ins. New human-authored Poly Haven resources and their license URLs are documented in ASSET_LICENSES.md. The native asset pipeline uses the official Poly Haven API and downloads model dependencies before the app is built. The legacy Mint/Innerscene model downloads still need individual license verification; see ASSET_LICENSES.md before treating the entire bundled set as verified CC0/free-commercial.

## Build
Open GitHub Actions → Native iOS unsigned IPA. The workflow downloads and bundles assets before generating the Xcode project, then builds without code signing and uploads MaanWorld-unsigned-IPA.

The unsigned IPA still requires signing/sideloading. A successful CI build does not replace real-device visual, performance, animation or crash testing.
