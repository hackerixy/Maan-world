# MW Production Blueprint

## Product target

Native iOS open-world action-adventure. SwiftUI owns interface and accessibility; SceneKit owns 3D simulation and Metal-backed rendering; AVAudioEngine owns game audio. A small bootstrap app downloads signed, versioned content packs on demand. This document defines the production target; it is not a claim that every listed system is already implemented.

## 1. Architecture

~~~text
AppCoordinator
 ├─ SettingsStore       ├─ SaveRepository
 ├─ AssetStreaming      ├─ AudioDirector
 └─ GameSession
      ├─ WorldRuntime
      │   ├─ WorldStreamer / ChunkGraph / LODController
      │   ├─ EnvironmentClock / WeatherDirector
      │   └─ AmbientPopulation / WorldEventDirector
      ├─ PlayerRuntime
      │   ├─ CharacterAssetLoader / Animator / Locomotion
      │   ├─ CombatController / Inventory / Progression
      │   └─ CameraRig
      ├─ NPCSimulation / Dialogue / Factions
      └─ QuestDirector / FastTravel / Map
~~~

Use constructor injection. Gameplay code depends on protocols, not SwiftUI views or global singletons. Cross-system notifications use typed events. Persist gameplay state; treat SceneKit nodes as transient presentation objects.

Recommended source groups: App, Core/DI, Core/Events, Core/Clock; UI/Boot, UI/MainMenu, UI/Settings, UI/HUD, UI/Pause, UI/Map; Rendering/Scene, Rendering/Character, Rendering/World, Rendering/Effects; Streaming/Manifest, Streaming/Downloader, Streaming/Cache, Streaming/Integrity; Gameplay/Player, Combat, NPC, Dialogue, Quests, Inventory, Crafting, Factions, Events, Travel; Audio; Persistence; Services/GameCenter; Services/Cloud; Tests/Unit, Tests/UI and Tests/Integration.

## 2. Boot and main menu

Use an explicit BootState machine: cold → logo → manifest check → critical content download → menu scene setup → ready. Errors expose retry and diagnostics. Do not sequence launch with arbitrary sleep delays.

The menu is a SwiftUI composition over an isolated SCNView. Its character preview and gameplay character use the same CharacterAssetLoader, manifest identity, rig validation and animation controller. The preview scene has its own camera, key/fill/rim lights and turntable controller. Never create a fallback capsule when import fails: show a clear retry state and log package ID, checksum, importer error and validation report.

Menu actions: Continue loads the newest valid save; New Game creates a profile; Play enters the active session; Characters opens loadout; Settings opens persisted settings; Credits opens legal/credits. iOS does not support an app-provided Quit action; users leave via the system.

## 3. Settings

Persist a versioned Codable settings document atomically. Dedicated adapters apply:
- GraphicsSettings → renderer scale, frame pacing, shadow and post-processing budgets.
- AudioSettings → AVAudioMixerNode bus gains.
- ControlsSettings → input mapping, sensitivity and dead zones.
- AccessibilitySettings → Dynamic Type, VoiceOver labels, captions, contrast and color filters.
- DownloadSettings → cellular policy, quality tier, Wi-Fi-only toggle and storage cap.
- DifficultySettings → combat tuning profile.

Use UserDefaults only for small preferences. Save game state in versioned files or SQLite; iCloud is an optional conflict-aware sync layer. Never sync transient scene nodes.

## 4. Character correctness

Accept a character package only after checksum verification, dependency resolution, GLTF import, non-empty geometry, finite bounds, skeleton/skinner validation, material/texture validation and required animation discovery. Metadata records axis convention, forward vector, units-per-meter, root-motion policy and expected height.

Normalize in a parent transform node; do not overwrite imported skeleton transforms. Keep visual root separate from gameplay capsule/collision. Locomotion states: idle, walk, run, sprint, jump-start, airborne, land, crouch, interact, attack, hit and death. Blend by speed and grounded state. Root motion is either consistently extracted into the motor or disabled; never mix root motion and manual translation.

Menu and gameplay instantiate the same immutable imported rig template via safe deep clone. Validate the actual downloaded model on device. Log mesh count, skinner count, animation names, bounds and rendered-frame readiness. A successful file download is not a successful character import.

## 5. Open world

### Coordinates and chunks

Use a deterministic world coordinate system in meters. Divide the world into streamed chunks (for example 256m × 256m) with stable IDs and neighbor links. A chunk descriptor includes biome, bounds, spawn tables, collision bundle, navigation data, visual bundle, audio zones, POIs and dependency IDs. Load a 3×3 neighborhood around the player initially; expand based on movement speed, camera direction and memory budget. Keep collision/navigation data available before enabling traversal.

Chunk lifecycle: unloaded → queued → downloading → verifying → decoding → resident → active → cooling → evicted. Only the world owner queue commits scene mutations. Download/decode work occurs off the render thread. Activation is transactional: add collision, navigation, visuals and audio together; roll back on failure.

### LOD and streaming

Each large asset has LOD0/1/2/3 or impostor variants with screen-space thresholds and hysteresis. Avoid LOD thrashing. Use occlusion queries only where profiling proves beneficial; use coarse visibility cells and frustum culling first. Merge static geometry by material/region where it reduces draw calls without breaking streaming. Keep collision meshes simplified and separate from render meshes.

### Biomes and identity

Design biome data, not hard-coded scene branches:
- Central urban core: dense mixed-use blocks, traffic, plazas and vertical traversal.
- Old town: narrow streets, courtyards, heritage façades and alleys.
- Coastal region: waterfront, promenade, docks, salt-weathered surfaces and gull audio.
- Desert outskirts: dunes, rock formations, dry vegetation and dust events.
- Parklands/lakeside: trails, canopy, water edge, wildlife and quieter ambient mix.
- Industrial quarter: warehouses, yards, cranes, loading routes and machinery audio.
- Highland/outer ridge: elevation changes, switchbacks, viewpoints and wind.

Each biome owns material palette, vegetation, ambient audio, weather weights, NPC archetypes, event pools and POI density.

### Verticality and traversal

Use authored elevation fields and walkable navigation surfaces, stairs, ramps, elevators and climb/interact volumes. Validate navigation connectivity across chunk borders. Add rooftops, parking structures, bridges, tunnels, underground access and lookout points. Gate inaccessible vertical routes with explicit traversal states rather than invisible walls.

### Time and weather

A deterministic world clock stores world time and time scale. Sun/moon direction and color derive from solar elevation; blend sky, ambient, fog, exposure and emissive windows. WeatherDirector uses seeded transitions between clear, overcast, rain, storm, fog, heat haze and dust. Weather changes material wetness, puddles, particle budgets, visibility, NPC schedules and audio snapshots. Keep gameplay-relevant weather deterministic for save/replay.

### Ambient life and traffic

Spawn pedestrians and wildlife from biome-specific weighted tables. Use a bounded active simulation radius; distant agents become lightweight schedule records. Pedestrians use navigation corridors, local avoidance and interaction anchors. Traffic uses lane graphs, signal state, speed limits, obstacle braking and pooled vehicles. Spawn only when route and collision data are resident. Despawn safely outside the active simulation radius.

### POIs, exploration and events

POIs have stable IDs, discovery state, reward tables, map icon, interaction type and quest hooks. Exploration rewards include lore, crafting materials, fast-travel unlocks, cosmetic items and achievements. WorldEventDirector evaluates location/time/weather/faction predicates, cooldowns and player progression. Events include supply convoy, street race, rescue call, wildlife sighting, faction patrol and storm shelter request. Events must not spawn in unloaded or inaccessible chunks.

## 6. NPC and AI

NPC data is authored as Codable archetypes: appearance package, faction, schedule, dialogue graph, navigation profile, perception radius, reaction table and voice bank. Schedule simulation advances cheaply off-screen; full behavior trees activate near the player.

Use a hierarchical state machine: scheduled activity → investigate → greet/flee/assist/hostile → combat/evade → return to schedule. Perception combines distance, line of sight, noise and faction reputation. Combat AI uses cover points, attack ranges, cooldowns, squad roles and difficulty scaling. Dialogue graphs use typed nodes and validated links; quest choices update reputation and world flags.

Faction reputation is a bounded value with thresholds and event consequences. Persist values and important world flags, not runtime AI objects. Companion AI uses follow distance, out-of-sight recovery, command wheel and combat role.

## 7. Audio

Use AVAudioEngine with separate buses for master, music, SFX, dialogue, ambience and UI. Route all gains through SettingsStore. Spatial emitters use distance attenuation, occlusion approximation and biome audio zones. MusicDirector crossfades adaptive stems based on exploration, danger, combat, weather and story state. Audio assets are streamable; short UI/critical SFX may be in the bootstrap pack. Handle audio interruptions, route changes, backgrounding and resume.

## 8. Remote asset streaming

### Manifest

Serve a signed JSON manifest over HTTPS. Each asset record contains stable ID, version, URL, byte size, SHA-256, content type, license name, license URL, creator, dependencies, platform minimum, quality tier and priority. Reject unsigned/invalid manifests, downgrade attempts and unknown license states.

### Download pipeline

Use URLSession background configuration for resumable downloads. Queue priorities: boot UI/audio → player rig + animations → spawn chunk collision/navigation → spawn chunk visuals → nearby chunks → optional high-resolution textures/audio. Use bounded concurrency and cellular policy. Verify size and SHA-256 before atomic rename into cache. Never load partially downloaded files.

### Cache

Store in Application Support, partitioned by content version. Maintain an index with last access, byte size, dependency references and pin state. Pin boot assets and current/neighbor chunks. Evict least-recently-used unpinned assets when storage budget is exceeded. Offline mode uses only verified cached versions. Manifest rollback must not delete the last known-good pack.

### Progress and errors

Expose aggregate and per-pack progress, bytes/sec, ETA, pause/resume/cancel, retry with exponential backoff and a clear offline state. UI observes a MainActor view model; downloads never block the main thread. A failed optional asset cannot prevent world startup; a failed critical player/starting-area package blocks entry with actionable retry.

## 9. Gameplay systems

- Player motor: fixed-step simulation, acceleration, friction, grounded checks, jump buffering, coyote time, slope handling and collision capsule.
- Camera: spring arm, collision sweep, shoulder swap, first/third-person modes, sensitivity and accessibility assist.
- Combat: input buffering, target selection, hitboxes/hurtboxes, stamina, damage types, invulnerability windows and deterministic combat events.
- Inventory: item definitions by ID, stack limits, equipment slots, weight/encumbrance and transaction-based mutations.
- Crafting: recipe graph, required quantities, station requirements, output validation and upgrade tiers.
- Quests: state machine with objective graph, prerequisites, branching outcomes, rewards and save migration.
- Map: chunk/POI map data, fog-of-war, player marker, compass and route planning; minimap updates at lower frequency than render.
- Fast travel: unlocked POIs, travel cost/time, safety restrictions and destination chunk prefetch.
- Save: versioned Codable snapshot, atomic write, checksum, backup rotation and migration tests. Save player transform, inventory, quest flags, discovered POIs, world clock, faction state and event outcomes.
- Game Center: achievements/leaderboards behind availability checks; offline achievement queue.
- Photo mode: pause simulation, camera orbit/FOV, exposure, depth-of-field and hide HUD.
- Difficulty: data-driven tuning profiles, never hard-code difficulty checks throughout gameplay.

## 10. Core protocol contracts

~~~swift
protocol AssetStreaming: Sendable {
    func ensureAvailable(_ ids: [String], priority: AssetPriority) async throws
    func progress(for id: String) -> AsyncStream<AssetProgress>
    func localURL(for id: String) async -> URL?
}

protocol SaveStoring: Sendable {
    func loadLatest() async throws -> SaveGame?
    func save(_ snapshot: SaveGame) async throws
}

protocol WorldChunkLoading: Sendable {
    func updateInterest(center: WorldCoordinate, velocity: Vector2) async
    func unloadOutsideBudget() async
}

protocol SettingsPersisting: Sendable {
    func load() async throws -> GameSettings
    func save(_ settings: GameSettings) async throws
}
~~~

Use actors for mutable services such as downloader, cache index and save repository. SceneKit nodes are not Sendable; construct/decode off-thread where safe, then attach on the scene owner queue.

## 11. Performance and release gates

- Target stable 60 FPS on supported recent devices; offer 30 FPS quality mode and dynamic resolution.
- Profile CPU, GPU, memory, thermal state and frame pacing on physical devices.
- Avoid per-frame allocations; pool particles, transient effects and vehicles.
- Limit active NPC/vehicle counts; use distance-based simulation tiers.
- Compress textures appropriately; stream mip/quality variants.
- Use Instruments (Time Profiler, Allocations, Leaks, Core Animation, Metal System Trace).
- Test memory warnings, thermal throttling, low storage, airplane mode, interrupted downloads, corrupted assets, backgrounding and save migration.
- Release gate: zero critical crashes, no missing player model, no placeholder assets, no unverified licenses, successful cold install and offline cached launch, tested signing/export and documented device performance.

## 12. GitHub secrets and signing

Create a protected GitHub Environment named production and store:
- IOS_P12_BASE64: base64-encoded Apple Distribution .p12.
- IOS_P12_PASSWORD: certificate export password.
- IOS_PROFILE_BASE64: base64-encoded App Store provisioning profile.
- IOS_PROFILE_NAME: exact provisioning profile name.
- APPLE_TEAM_ID: Apple Developer Team ID.
- APP_STORE_CONNECT_API_KEY_ID, APP_STORE_CONNECT_ISSUER_ID, APP_STORE_CONNECT_API_KEY_P8: App Store Connect API credentials.

Generate the certificate and provisioning profile in the Apple Developer portal; export the private key only on a trusted machine. Base64 encode with 'base64 -i file.p12 | pbcopy' on macOS. Never print secrets in CI logs. Restrict environment approval to release maintainers. The release workflow falls back to an unsigned IPA when signing secrets are absent; TestFlight requires valid App Store Connect API credentials and a correctly signed IPA.

## 13. Branch protection

Protect main: require pull requests, at least one approval, dismiss stale approvals, require conversation resolution, require successful iOS Build, iOS Tests, SwiftLint and Asset Validation checks, require branches up to date, block force pushes and deletion. Restrict production environment access and release workflow dispatch to trusted maintainers.
