# Chess.com In-App Engine

A patcher that adds a Stockfish 19 panel **inside** the stock chess.com Android
app. The board is read from the app's own `ChessBoardView`, so no screen
capture, no accessibility service and no draw-over-other-apps permission are
needed. The engine output appears as a small draggable card in chess.com's
window.

There is no prebuilt modded APK: chess.com's code is not redistributed. You
download the official bundle on your own device and this patcher turns it into
a re-signed, installable split set.

> Engine assistance is banned in most chess.com online games and can get the
> account closed. Intended uses: reviewing your own games, bot games, puzzles
> and offline analysis.

## How it works

`chesscom-mod.sh` rewrites the bundle with plain zip surgery; nothing is
decompiled or rebuilt.

| Change | Where |
|---|---|
| `com.zertex.mod.ModProvider` declared as the last provider | `AndroidManifest.xml` |
| Panel, reflection and UCI code as `classesN.dex` (next free slot) | base APK |
| Stockfish 19 binary as `lib/arm64-v8a/libzertex.so` | base APK |
| `LICENSE` notice as `assets/zertex-license.txt` | base APK |

- The provider's `onCreate()` runs at process start, before any activity, so it
  can register lifecycle callbacks and attach the panel to whichever activity
  later shows a `ChessBoardView`.
- A transparent `ArrowView` is laid exactly over the board and draws the
  MultiPV lines as arrows (1–5, chosen in the panel), labelled `#1`..`#5` at
  the tip. Colour compares each line with the engine's best move: blue = best,
  green = as good, grey = playable, red = a mistake.
- The Ink Matrix + Glass panel has a White/Black switch, a 6dp vertical WDL rim
  on the left edge, tap-to-filter rows with a dim PV continuation, a settings
  drawer (arrow count and background up front; time/depth/threads/hash folded
  under "Lanjutan"), a minimize button that shrinks it to a header capsule, and
  a hide button that leaves only a small translucent bubble. The whole card is
  draggable and remembers its position; tap the bubble to restore the panel and
  the arrows.
- Depth and time are sent together (`go depth N movetime T`), so a deep search
  can be capped without lowering the depth setting. Info lines stream into the
  panel every 250 ms while Stockfish is still thinking; a finished position is
  cached in memory (last 64 positions, keyed by FEN and engine settings), so
  stepping back through the game is instant.
- `getPositionWithPremoves()` (falling back to `getPosition`/`getBoard` and any
  no-argument accessor returning a FEN) is called by reflection. A renamed
  method only disables the panel; it cannot crash chess.com.
- chess.com sets `extractNativeLibs=true`, so Stockfish lands in
  `nativeLibraryDir`, the one app-owned path Android 10+ still lets an app
  execute. The APK entry is renamed to `libzertex.so`; the loader in the dex
  asks for that name, so a build that renames the library without also editing
  the loader cannot start the engine. The downloaded binary itself is still the
  official Stockfish `libstockfish.so`.
- The panel header and credit card always show **Zertex**; the drawer also
  shows the injected dex hash and the APK signing certificate. If the author
  string is changed without updating its seal, the panel warns and the engine
  refuses to search.
- Every untouched zip entry keeps its original bytes, compression method and
  timestamps. The signature is emitted by a small pure-Python v2 signer, so the
  patcher runs in Termux without Java or the Android SDK.

Splits are **not merged**. `split_config.xhdpi.apk` has its own
`resources.arsc` with resource IDs that do not exist in the base, so a
base-only APK would throw `Resources.NotFoundException`. The patcher re-signs
the base and every split with the same key and you install them together.

## Requirements

- arm64-v8a phone, Android 10 (API 29) or newer
- the chess.com split bundle: `base.apk` plus `split_config.arm64_v8a.apk`,
  `split_config.xhdpi.apk`, `split_config.in.apk` (names may vary slightly with
  the app version)
- Termux or any Linux with `python3`, `tar`, `base64`, `awk`, `curl`
  (`pkg install python` in Termux)
- roughly 350 MB free while patching (the 126 MB base is copied once)

The patcher is version-tolerant but assumes the class names in
`PositionReader`. If a future chess.com release renames them, check
`adb logcat -s ZertexMod`.

## Get the bundle

With a PC and USB debugging:

```bash
adb shell pm path com.chess
# package:/data/app/~~.../base.apk
# package:/data/app/~~.../split_config.arm64_v8a.apk
# ...
adb pull /data/app/~~.../base.apk
adb pull /data/app/~~.../split_config.arm64_v8a.apk
adb pull /data/app/~~.../split_config.xhdpi.apk
adb pull /data/app/~~.../split_config.in.apk
```

Or export the installed app with a split-aware tool such as SAI. Keep every
file in one folder.

## Patch

```bash
sh chesscom-mod.sh --base base.apk --splits .
```

Output goes to `chesscom-mod-out/`:

```
base.apk  split_config.arm64_v8a.apk  split_config.in.apk  split_config.xhdpi.apk
```

Stockfish is downloaded once from this repository's release and checked against
a pinned SHA-256. To patch offline, pass `--stockfish /path/to/libstockfish.so`.

Other options: `--out DIR`, `--install` (adb uninstall + `install-multiple`,
asks first; `--yes` skips the prompt).

### Clone mode

`--clone` gives the bundle its own package id (`com.chess.mod`, label
"Chess Mod") so it installs **beside** the official chess.com app:

```bash
sh chesscom-mod.sh --base base.apk --splits . --clone
# output: chesscom-mod-clone-out/
```

The patcher renames the manifest package, every provider authority and the
custom permission; class names, resources and split names stay untouched, so
the split set still installs as one app. Use `--package com.example.engine` to
pick a different id. The clone still cannot use Google sign-in (re-signing
breaks the signature-bound OAuth client); guest or email + password works.

## Install

The mod uses a different signing key, so the stock app must be uninstalled
first. That clears local app data; your account and games are server-side.

```bash
adb uninstall com.chess
adb install-multiple chesscom-mod-out/base.apk \
    chesscom-mod-out/split_config.arm64_v8a.apk \
    chesscom-mod-out/split_config.xhdpi.apk \
    chesscom-mod-out/split_config.in.apk
```

On the phone, open the output folder with SAI (Split APKs Installer) or another
split-aware installer and choose "install". Do not update the app from Play
Store afterwards; the signature will not match.

## Settings

The slider button in the header opens the drawer:

| Setting | Values | Notes |
|---|---|---|
| Jumlah panah | 1–5 | MultiPV; re-searches the current position |
| Kedalaman | Auto, 12, 16, 20, 24 | Auto = no depth cap; time decides |
| Batas waktu | Bebas, 1, 2, 3, 5 s | Optional movetime cap, combined with depth |
| Thread CPU | 1, 2, 4 | Stockfish thread count |
| Memori hash | 16, 64, 128 MB | Transposition table size |

Depth, time, threads and hash live under the "Lanjutan" fold; arrow count and
background stay visible. Depth and time combine: depth 24 + 3 s means "search as
deep as possible, but stop after 3 seconds"; depth 24 + Bebas keeps the full
depth-24 search. Auto + Bebas is a 0.9 s search; Auto + a time cap uses exactly
that movetime. Values live in the `chessmod` preferences and apply on the next
search. The drawer also switches the background between solid and glass (glass
is the default), and "Sembunyikan panel" turns the whole card into a 40dp bubble
at 76% opacity; tap the bubble to bring the panel and its arrows back.

## Limitations

- A future chess.com update can rename the board class or position accessor. The
  panel then stays on "posisi belum terbaca" instead of crashing; check
  `adb logcat -s ZertexMod` and update `PositionReader`.
- The re-signed app may fail Play Integrity / Firebase App Check. Some online
  features may refuse to work even though the UI opens.
- Online engine assistance violates chess.com's rules; use it for review, bot
  games, puzzles or offline analysis only.
- The bundle must be arm64 and include the splits; a base-only APK is rejected
  on purpose.

## Build

CI builds the dex, runs the self-test and assembles the single-file patcher:

```
.github/workflows/chesscom-mod-build.yml
```

Locally (needs JDK 17 and Android SDK build-tools 35 + platform 35):

```bash
cd chesscom-mod
javac -source 8 -target 8 \
    -bootclasspath "$ANDROID_HOME/platforms/android-35/android.jar" \
    -d build/classes mod/src/com/zertex/mod/*.java
find build/classes -name '*.class' -print0 | \
    xargs -0 "$ANDROID_HOME/build-tools/35.0.0/d8" --min-api 28 \
    --lib "$ANDROID_HOME/platforms/android-35/android.jar" --output build/dex
cp build/dex/classes.dex patcher/classes.dex
python3 patcher/selftest.py    # on-device: --manifest <binary AXML>
bash scripts/make_patcher.sh
```

## Files

```
mod/src/com/zertex/mod/   Java injected into the app
LICENSE                  Zertex source-available license (bundled into the APK)
patcher/apkzip.py       raw zip reader/writer (no recompression of old entries)
patcher/axml_patch.py   recursive binary-XML manifest editor
patcher/apksign.py      APK Signature Scheme v2 signer (RSA/SHA-256)
patcher/build_mod.py    CLI: validate bundle, patch, re-sign, print install command
patcher/selftest.py     aapt2 -> patch -> sign -> apksigner verify
scripts/make_patcher.sh assembles dist/chesscom-mod.sh
keystore/               public signing material (no secret; see README there)
```

## Authorship & license

This project is by **Zertex**. The official source is
[github.com/az925-crypto/Render](https://github.com/az925-crypto/Render), and
the only official downloads are the assets attached to the
[`chesscom-mod-v1.0.0`](https://github.com/az925-crypto/Render/releases/tag/chesscom-mod-v1.0.0)
release.

- The injected provider is `com.zertex.mod.ModProvider`, the engine entry is
  `lib/arm64-v8a/libzertex.so`, and the license asset is
  `assets/zertex-license.txt`.
- The official APK signing certificate SHA-256 is
  `DE:7A:4F:E0:42:18:21:86:D7:E7:6E:4C:43:D7:8D:B4:3D:72:AB:13:F3:7A:95:49:B2:68:C3:EC:37:54:F4:7E`.
- Release notes publish the SHA-256 of `classes.dex`; the drawer shows the
  first 12 hex characters as `Build ...`. A different hash means the dex was
  rebuilt, even if the visible credits were kept.
- [`LICENSE`](LICENSE) forbids rebranding, removing credits, paid
  redistribution and distributing modified builds.

No client-side check can stop a determined repacker: the dex can be patched and
the panel can be rebuilt. The checks are speed bumps plus evidence. If a build
does not show Zertex, or its `Build` hash does not match the official release,
treat it as an unofficial copy. The release page and this repository are the
authoritative source.

## Signing key

`keystore/` contains the private key on purpose: patching has to happen
off-device from the same public key so every build is installable over the
previous one. It is a self-signed key for this mod only; it has no relation to
Google or chess.com. Because the key is public, only install a patched build
you produced yourself.

## Engine licence

The patcher and injected code are source-available under the
[Zertex license](LICENSE): personal use, no rebranding, no paid redistribution.
Stockfish is GPLv3; the binary is fetched from the official
[Stockfish 19 release](https://github.com/official-stockfish/Stockfish/releases/tag/sf_19);
source is available there. The patcher itself is not affiliated with chess.com.
