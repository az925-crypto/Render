# ESP Live — Arena Breakout Mobile

Screen-capture ESP for `com.proximabeta.mf.liteuamo` (Arena Breakout-Lite 1.0.516.516).
The app mirrors the display through the Android MediaProjection API, runs a
YOLOv8 person detector on each frame on-device, tracks boxes across frames and
draws them in a touch-transparent overlay above the game.

No root. No game process access. No memory reads, hooks, injection or input
synthesis. The game is observed exactly the way a screen recorder observes it.

## Pipeline

```
MediaProjection -> VirtualDisplay -> ImageReader (RGBA)
    -> letterbox to model input -> YOLOv8s 1024 INT8 (TFLite, XNNPACK CPU)
    -> person-class decode -> NMS -> constant-velocity tracker
    -> full-screen TYPE_APPLICATION_OVERLAY box layer
```

- Capture is rebuilt automatically on display rotation (portrait menu, landscape game).
- Optional **Precision scan** runs one quadrant per frame at native density and
  merges it with the full-frame pass. Better on distant targets, roughly two
  inferences per frame.
- **Model input** selects the inference resolution (512/640/768/1024). The graph
  is resized at runtime; if the export rejects a size, the detector falls back
  to the native 1024 shape. Lower is faster, higher finds smaller targets.
- Tracker assigns stable IDs, survives short detection gaps and prunes lost
  tracks after ten misses.

## Usage

1. Install the arm64 debug APK on the phone.
2. Open **ESP Live**, grant overlay permission when asked.
3. Enable **ESP Players** and/or **ESP Bots**. The system screen-capture dialog
   appears once per session — accept it.
4. Start Arena Breakout. The box layer stays above the game; the floating menu
   button stays draggable.
5. Tune **Confidence**, **Model input**, box colours and transparency in Settings.
   Changes apply live while the service is running.

The menu can also run as a floating overlay (Settings → Floating overlay mode),
so toggles stay reachable while the game is in the foreground.

## What the boxes mean

The detector has one class: COCO `person` (class 0). Arena Breakout bots and
players share the same humanoid silhouette, so the app cannot attribute a box
to bot or player from pixels alone. Both menu rows drive the same detection
stream; the active row chooses the colour and the label:

- only Players on → player colour, label `P`
- only Bots on → bot colour, label `B`
- both on → player colour, label `E`

Boxes are lagged by capture + inference latency. No depth, no distance, no
occlusion reasoning.

## Model

`app/src/main/assets/yolov8s_1024_int8.tflite`

- YOLOv8s, COCO, INT8 TFLite, 1024×1024 input, output `[1,84,21504]`.
- SHA-256 `036f778c5c87f36726fc40f61ad82edaf6c0613e5c620677d4cea810f9677de4`
- Source: <https://huggingface.co/anan19990108/yolov8s-1024-int8-tflite>
- Licence: AGPL-3.0 (Ultralytics YOLOv8 export).
- The asset is stored uncompressed (`androidResources.noCompress`) so TFLite can
  mmap it directly.

To swap in another YOLOv8 TFLite export, keep the `[1,84,N]` / `[1,N,84]` output
contract and replace the asset; the detector reads quantization parameters and
output orientation at runtime.

## Build

GitHub Actions workflow `build-esp-live.yml` in `az925-crypto/Render`:

- JDK 17, Android SDK 35, Gradle 8.7
- `gradle test` (geometry/NMS/config unit tests)
- `gradle :app:assembleDebug`
- artifact: `esp-live-debug-apk`

## Troubleshooting

- **Black capture / no boxes at all**: a few games set `FLAG_SECURE`, which makes
  the system screen capture return black frames. Confirm with the built-in screen
  recorder; if that is also black, no screen-capture ESP can see the game.
- **FPS is fine but targets are missed**: raise **Model input** to 1024, enable
  **Precision scan**, and lower **Confidence**.
- **Service stops when the app is swiped away**: disable battery optimization for
  ESP Live and allow background activity in the OEM settings.
- **Menu button only, no panel**: fixed in 1.0.1 — the panel now opens on launch.
  If it still happens, tap the round button once.

## Limits

- Only `arm64-v8a` is packaged.
- Debug-signed APK; Android may warn on install.
- The screen-capture consent dialog appears on every fresh capture session.
- Inference speed depends on the SoC; watch the footer FPS counter and drop the
  model input size if it is too low.
- The detector is a generic COCO person model, not trained on Arena Breakout
  screenshots. Small, heavily occluded or camouflaged targets will be missed.
  The next accuracy step is capturing labelled in-game frames and fine-tuning
  the model — the live pipeline does not need to change for that.
- Overlays do not appear in the captured frames as targets: box outlines are
  thin and the detector does not fire on them in practice.

## Layout

```
esp-live/
├── README.md
├── settings.gradle.kts
├── build.gradle.kts
└── app/
    ├── build.gradle.kts
    └── src/
        ├── main/
        │   ├── AndroidManifest.xml
        │   ├── assets/yolov8s_1024_int8.tflite
        │   └── java/com/ollie/modmenu/
        │       ├── MainActivity.kt
        │       ├── config/        (legacy config schema, extended)
        │       ├── core/
        │       ├── live/          (capture, detector, tracker, overlay, service)
        │       └── ui/            (menu, rows, settings)
        └── test/java/com/ollie/modmenu/
            ├── ConfigSnapshotTest.kt
            └── DetectionMathTest.kt
```
