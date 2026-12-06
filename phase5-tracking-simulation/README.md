# Phase 5 — Auto Aim Tracking Simulation

Independent synthetic target-tracking simulation. No game process, injection,
hooking, memory access, anti-cheat bypass, live-player targeting, real game
screenshots, or extracted APK assets.

Consistent with the three project concepts: ESP Bot and ESP Player supply the
synthetic target classes; Auto Aim is represented only as a tracking simulation
with no input actuation.

Run locally:
```
python3 -m unittest test_tracker.py
python3 generate_tracks.py --seed 20261207 --out fixtures/v1
python3 evaluate_tracks.py --tracks fixtures/v1/tracks.json --out out
```

CI workflow: `phase5-tracking-simulation.yml`. Artifacts include tracks JSON,
result JSON, test log, and trajectory/snapshot visualizations.
