# Apex Vanta GP — Golden Mile

A 3D motorcycle racing game for Android, built with **Godot 4.4** using the
**Mobile (Vulkan) renderer — OpenGL ES is not used anywhere**. The circuit
blends two reference environments into one loop:

- **Wheatland Plains** — golden wheat fields, warm hazy light, a straight
  rural two-lane highway with white edge lines (reference 1)
- **Pinewood Forest** — winding forest curves, lush meadows, roadside trees
  and utility poles with sagging wires (reference 2)

## Gameplay

- Parked-bike hero intro with a slow cinematic orbit — press **RIDE** / **F**
  to mount, exactly like the reference games' "Mount bike" prompt
- Arcade motorcycle physics: throttle/brake/reverse, steering with lean,
  handbrake slides, wheel spin, gear/RPM model, off-road slowdown and dust
- Full lap of the Golden Mile with checkpoints, lap timing and best-lap
  tracking, wrong-way detection, and reset-to-track
- En-route HUD inspired by the references: speedometer, RPM bar, gear, lap /
  time, FPS readout, sound / reset controls
- One camera: a first-person cockpit/handlebar view. No rider character is
  shown — only the front of the motorcycle (bars, mirrors, windscreen,
  fairing) from inside the cockpit

**Controls** — Touch: large on-screen ◀ ▶ steering pads and THROTTLE/BRAKE
pedals with true multi-touch (hold the throttle and steer simultaneously).
Keyboard: WASD/arrows, SPACE handbrake, **F** ride, **R** reset, **M** mute,
ESC menu. Gamepad triggers/stick also work.

## Graphics & performance

- Godot 4.4 **Mobile renderer on Vulkan** (no OpenGL ES), ETC2/ASTC texture
  compression, MSAA 2×, ACES tone mapping, warm fog/sky atmosphere
- Everything is custom meshwork generated in code — swept-tube frame and
  exhaust, lathed fuel tank, spoked wheels with tread knobs, extruded
  fairings/seat/profiles, a spline road ribbon with a painted worn-markings
  texture, procedural heightfield terrain (green biomes throughout),
  recursively branched trees with leaf-card canopies, instanced wheat/grass
  with a wind shader, farms, fences, hay bales, power lines and a distant
  mountain ring. No primitive cube/sphere/cylinder stand-ins are used.
- Performance tuning (v1.0.4) — the same models, textures and vegetation
  counts as before; there is **no DirectionalLight3D** (lighting is sky
  ambient/reflection only, so no shadow pass runs at all) and the render
  scale starts at 0.50:
  vegetation is split into 120 m spatial chunks (~390 MultiMesh nodes) so
  **frustum culling** (camera passes) and per-chunk **distance
  culling** actually skip off-screen instances; **occlusion culling** is
  enabled with occluder volumes on the farm buildings; **physics
  interpolation** keeps motion smooth when the display refresh (90/120 Hz)
  is faster than the 60 Hz physics tick; **dynamic resolution scaling**
  (0.50–1.00, FSR-upscaled, starting at 0.50) adapts only the internal
  render scale to hold the display refresh rate on weaker GPUs; driving physics does
  a single cached nearest-track lookup per tick; HUD text updates only on
  change; and the frame rate is **unlocked** (`Engine.max_fps = 0`, vsync
  off) so a 90/120 Hz display runs at its refresh rate. An enlarged audio
  output buffer (30 ms) prevents engine/wind loop stutter.

  **Optimization technologies used:**
  - **No DirectionalLight3D** — no directional light node and no shadow
    pass at all; lighting is sky ambient + sky reflection only
  - **Unlimited FPS** — `Engine.max_fps = 0`
  - **VSync Disabled** — `display/window/vsync/vsync_mode = 0`
  - **Android Frame Pacing (Swappy)** — `enable_frame_pacing = true`
  - **Dynamic Resolution Scaling** — adaptive `scaling_3d_scale`
    (0.50–1.00, starts at 0.50) targeting the display refresh rate
  - **FSR Upscaling** — `Viewport.SCALING_3D_MODE_FSR`
  - **Frustum Culling** — vegetation split into 120 m spatial chunks
    (~390 MultiMesh nodes, culled per chunk by the camera)
  - **Distance Culling** — per-chunk `visibility_range_end`
    (grass 340 m, wheat 520 m, bushes 600 m, rocks 700 m, trees 750 m)
  - **Occlusion Culling** — `use_occlusion_culling = true` with manual
    `BoxOccluder3D` volumes on the farm buildings
  - **MultiMesh Instancing** — ~40,000 wheat/grass/tree/bush/rock
    instances in a few hundred draw calls
  - **ETC2/ASTC VRAM Texture Compression** with generated mipmaps
    (`mipmaps/generate = true`, `compress/mode = 2`)
  - **Alpha Scissor** foliage rendering (no transparent-blend sorting cost)
  - **GPU Vertex-Shader Wind** — vegetation sway in the vertex shader
  - **Physics Interpolation** — 60 TPS physics, interpolated rendering
    and camera at 90/120 Hz
  - **Fixed-Timestep Physics** — 60 physics ticks/second, decoupled
    from render FPS
  - **Spatial-Hash Track Queries** — one cached nearest-track lookup
    per physics tick instead of repeated global searches
  - **Cached HUD Updates** — labels only re-set when their value changes
  - **GPU Particles** — `GPUParticles3D` for dust/exhaust
  - **Enlarged Audio Buffer** — `audio/driver/output_latency_msec = 30`
    (prevents engine/wind loop stutter)

- All textures and the engine/wind audio loops are procedurally generated
  by `tools/generate_assets.py` (numpy + Pillow) — no external assets.

## Build the APK

### GitHub Actions (automatic)

Pushing to `main` (or running the workflow manually) builds a signed,
installable **arm64 APK** and uploads it as a workflow artifact:
`.github/workflows/build-apk.yml` (Godot 4.4 headless + JDK 17 + Android
SDK build-tools 34, non-Gradle export preset, debug-key signed).

### Locally / in the Godot editor

1. Install **Godot 4.4** and open this folder; let it import assets.
2. *Project → Export → Android*, using the committed `export_presets.cfg`
   (package `com.ilhanpk.apexvantagp`, arm64-v8a only).
3. Android SDK + JDK 17 must be configured in Editor Settings.

## Project structure

```
scenes/main.tscn            entry scene
scripts/main.gd             game loop, physics, cockpit camera, HUD, audio, multi-touch
scripts/track_data.gd       circuit spline, terrain heightfield, nearest-track queries
scripts/world_builder.gd    terrain, road, gates, signs, poles+wires, farms, mountains
scripts/vegetation.gd       chunk-culled instanced wheat/grass/trees/bushes/rocks + colliders
scripts/bike_factory.gd     articulated motorcycle (custom meshes, no rider)
scripts/tree_factory.gd     branched procedural trees, bushes, rocks
scripts/mesh_kit.gd         swept/lathed/extruded mesh construction helpers
shaders/wind_tuft.gdshader  wind-sway foliage shader
textures/, audio/           generated by tools/generate_assets.py
tools/generate_assets.py    procedural texture + audio generator
```

## License

MIT — see `LICENSE`. Game code and generated assets are original work for
this repository. Godot Engine is MIT-licensed by the Godot contributors.
