# MW — MaanWorld

Native iOS open-world action-adventure project using Swift, SwiftUI, SceneKit and AVFoundation. The repository currently contains a native SceneKit world prototype and a separate legacy browser prototype; native iOS is the shipping direction.

> Status: the native unsigned iOS build compiles and packages in GitHub Actions. This does not mean all commercial gameplay systems, remote streaming, character presentation, or real-device performance validation are complete. See Docs/PRODUCTION_BLUEPRINT.md.

## Requirements
- macOS + Xcode 16+
- iOS 16 deployment target
- Swift 5.9+
- XcodeGen (brew install xcodegen)
- Python 3.10+

## Build

~~~bash
git clone https://github.com/hackerixy/Maan-world.git
cd Maan-world
brew install xcodegen
cd ios
xcodegen generate
open MaanWorld.xcodeproj
~~~

Select the MaanWorld scheme and an iPhone simulator or connected iPhone. Unsigned IPAs require signing/sideloading before installation.

## Repository
- ios/Sources — native Swift app, SceneKit engine, screens and importer
- ios/project.yml — XcodeGen project definition
- ios/asset-sources.json and ios/package_assets.py — current legacy offline asset pipeline
- ASSET_LICENSES.md — asset sources and license register
- .github/workflows — build, test, lint, release and asset-validation automation
- Scripts — CI validation
- Docs/PRODUCTION_BLUEPRINT.md — production architecture and delivery plan

## GitHub Actions
| Workflow | Purpose |
|---|---|
| iOS Build | Debug simulator and Release device compilation |
| iOS Tests | XCTest scheme and result bundle artifact |
| SwiftLint | Swift source linting |
| iOS Release | Unsigned IPA by default; optional signing and TestFlight |
| Asset Validation | Asset source and license-register checks |

## Asset policy and streaming
Only real assets with verifiable CC0 or free commercial-use licenses may ship. Record source, creator, license, checksum, format and dependencies. Never infer a license from a CDN URL.

Current limitation: the native app still uses build-time BundledAssets. The production target is a small bootstrap IPA with signed/versioned remote manifests, prioritized downloads, SHA-256 verification, cache eviction, offline reuse and progress UI. Keep the current fallback until interrupted-download, offline, corrupt-file and first-launch tests pass. Asset validation must not silently approve unknown licenses.

## Security and branch protection
Never commit certificates, provisioning profiles, App Store Connect keys or credentials. Configure a protected GitHub Environment named production and use the secrets listed in Docs/PRODUCTION_BLUEPRINT.md. Protect main with PR reviews and required build, test, lint and asset-validation checks; block force pushes and deletion.

## Licenses
Game code and third-party assets have separate licenses. See ASSET_LICENSES.md and upstream dependency licenses.
