# Native MaanWorld

Native iOS game built with SwiftUI + SceneKit. The browser version remains separate.

## Real world assets

The native build now imports the same licensed realistic asset family documented in the repository asset register:
- Five textured Mint CC0 city building models, instanced across the city.
- CC0 airport, hospital, police station and gas station landmark models.
- CC0 palm and eucalyptus trees, modern sedan, and matching Sam idle/walk character models.
- CC0 street lights, benches and bins.
- Poly Haven CC0 scanned grass, asphalt and concrete PBR sets (diffuse, normal and roughness maps).

GitHub Actions downloads these source assets into the temporary build workspace and bundles them inside the IPA. The installed game does not stream these models or textures from the network. The download step fails the build if a required asset is missing or empty; failed imports are logged and never replaced with primitive stand-ins.

GLB loading is provided by the MIT-licensed GLTFSceneKit package. Its source license is available at https://github.com/magicien/GLTFSceneKit.

## Controls and graphics

- Landscape iPhone/iPad layout.
- Touch joystick, camera controls, jump and vehicle interaction.
- Low / High / Ultra lighting and shadow presets.
- Imported model instances share cached geometry to limit repeated parsing.

## Build

Open GitHub Actions → **Native iOS unsigned IPA**. The workflow downloads the licensed assets, generates the Xcode project, builds without code signing and uploads the `MaanWorld-unsigned-IPA` artifact.

The unsigned IPA still requires signing/sideloading. A successful CI build does not replace real-device visual, performance, animation or crash testing.
