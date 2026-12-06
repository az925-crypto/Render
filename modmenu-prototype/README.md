# Mod Menu Prototype — Phase 3

Standalone Android UI prototype for Arena Breakout Lite research.

- Three interface features: **ESP Bot**, **ESP Player**, **Auto Aim**.
- All toggles default OFF and change UI state only.
- No game-process injection, memory manipulation, anti-cheat bypass,
  hooking, input injection, or live-player targeting.
- No detector, model, synthetic dataset, or Auto Aim tracking in this phase.
- Default `in_app` mode needs no special permission. Optional `floating`
  mode uses `SYSTEM_ALERT_WINDOW` only after explicit user selection.
- SAF image picker for user-selected still images. No network, no storage
  permission, no foreground service, no notification permission.

Build and unit tests run through GitHub Actions. See
`.github/workflows/build-modmenu-prototype.yml` at repository root.

Generated artifacts: debug APK, unit-test reports, and (when the emulator
job succeeds) a real screenshot of the in-app prototype.
