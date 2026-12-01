# REA notes — chess.com Android 4.10.28 and Chessis 22.3

Analysis performed on the APK set supplied with the task:

| File | Package | Version | Notes |
|---|---|---|---|
| `Catur_4.10.28-googleplay.apks` | `com.chess` | 4.10.28 (280125) | base + arm64 + xhdpi + in splits |
| `Chessis_22.3.apks` | `com.chessimprovement.chessis` | 22.3 (223) | reference app only |

Tools: `aapt2` resource dump, `jadx 1.5.6` single-class decompilation, `strings`
over the eight dex files. No code or artwork from either package is shipped in
this project.

## 1. chess.com — static findings

### Package and manifest

```text
package="com.chess"
versionCode=280125
versionName="4.10.28-googleplay"
minSdkVersion=28
targetSdkVersion=36
```

Permissions relevant to a companion app:

- `SYSTEM_ALERT_WINDOW` is **not** declared by chess.com. This is why the
  assistant must be a separate APK.
- `DETECT_SCREEN_CAPTURE` is declared. Android 14+ may show the system capture
  indicator/badge. The overlay cannot hide that; it is an OS signal.
- The main navigation is `com.chess.splash.SplashActivity` →
  `com.chess.home.HomeActivity`.
- Game screens observed in the manifest include
  `com.chess.features.daily.DailyGameActivity`,
  `com.chess.realchess.ui.game.RealGameActivity`,
  `com.chess.features.versusbots.game.BotGameActivityV2`,
  `com.chess.features.connectedboards.ConnectedBoardGameActivity`,
  and `com.chess.gamereview.v2.GameReviewActivity`.
- Live games are hosted inside the single-activity shell, so the overlay
  watches the **foreground package**, not an activity name.

### Board view

The board is a custom `ViewGroup`:

```text
com.chess.chessboard.view.ChessBoardView
```

Found in `res/layout/content_chessboard.xml`:

```xml
<com.chess.chessboard.view.ChessBoardView
    android:id="@+id/..."      <!-- resource 0x7f0b01f8 -->
    android:layout_width="match_parent"
    android:layout_height="match_parent" />
```

Decompiled class facts (`classes3.dex`):

```java
public class ChessBoardView extends ViewGroup
        implements com.chess.chessboard.view.viewlayers.l {
    public com.chess.chessboard.v2.s getTheme();
    public com.chess.chessboard.a getBoard();
    public com.chess.chessboard.vm.movesinput.y getPosition();
    public boolean getFlipBoard();
    public void setPositionFromHistory(com.chess.chessboard.vm.history.h);
    public void setTcnMoves(String);
    public void setPremoveType(com.chess.entities.PremoveType);
    public void setPromotionTargets(com.chess.chessboard.variants.PromotionTargets);
    public final void onLayout(boolean, int, int, int, int);
    public final void onMeasure(int, int);
    public final boolean onTouchEvent(MotionEvent);
}
```

`onTouchEvent` contains the sizing call the overlay cares about:

```java
dependencies.z0().a(motionEvent, dependencies.t().getSquareSize(), getFlipBoard())
```

so the square size is available at runtime from the view's dependencies
(`getDependencies$cbview_release()`), with `view.getWidth() / 8` as a safe
equivalent for the visual board rect.

### Position and FEN

`getPosition()` returns `com.chess.chessboard.vm.movesinput.y`
(`DisplayPosition`). Its first field is a variant position:

```java
public final class y {
    public final com.chess.chessboard.variants.e<?> a;
    public final j0 b;
    public final boolean c;
    public final com.chess.chessboard.variants.e<?> d;
}
```

The variant interface exposes the FEN directly:

```java
public interface e<THIS extends e<THIS>> extends b {
    ...
    String o();
}
```

That is the highest-value hook: `ChessBoardView.getPosition()` →
scan the `DisplayPosition` fields for a `com.chess.chessboard.variants.*`
object → call `o()`. It returns the exact FEN of the displayed position,
including side to move, castling and en passant.

`ChessBoardView.getBoard()` returns the smaller interface
`com.chess.chessboard.a`:

```java
public interface a {
    Piece c(com.chess.chessboard.s theme);
    Sequence<t> f();
    long n();
}
```

It is useful for piece identity but does not expose FEN; the variant object is
the better source.

### Theme and colours

`res/values` colour resources used by the board theme builder
(`com.chess.chessboard.v2.s.a.a(Context)`):

| Resource | ID | Value |
|---|---|---|
| `chessboard_fallback_black_square_bg` | `0x7f060071` | `#FF769656` |
| `chessboard_fallback_white_square_bg` | `0x7f060072` | `#FFEEEED2` |
| `coordinate_green_default_dark` | `0x7f06009c` | `#FF779952` |
| `coordinate_green_default_light` | `0x7f06009d` | `#FFEDEED1` |
| `highlight_green_default` | `0x7f06012e` | `#80FFFF33` |
| `highlight_hint_default` | `0x7f06012f` | `#7F1BACA6` |
| `highlight_red_default` | `0x7f060130` | `#80CB3532` |
| `possible_move_highlight` | `0x7f0604e7` | `#19000000` |
| `move_hint_arrow` | `0x7f060488` | `@color/green_90` |
| `board_highlighted_arrow_green` | `0x7f060048` | theme arrow |

`ChessBoardTheme.toString()` prints the field names, which confirmed the
semantic order: `darkSquareCoordinateColor`, `lightSquareCoordinateColor`,
`moveHighlightColor`, `premoveHighlightColor`, `possibleMoveHighlightColor`,
`dragHighlightColor`, `hintHighlightColor`, `hintArrowColor`.

The default green board (`#EBECD0` / `#779556`) is the first palette in
`BoardDetector`. The fallback pair (`#EEEED2` / `#769656`) is the second.

### Why there is no board API to call from outside

`ChessBoardView` is not exported, and the companion app is a different UID.
Reading its memory, its resources or its window content would require root,
a Frida gadget inside a modified APK, or accessibility text scraping. The
supported path is screen capture + CV. Frida is provided only for REA on a test
device.

## 2. Dynamic analysis

`frida/chesscom_hooks.js` hooks:

1. `com.chess.chessboard.view.ChessBoardView.onLayout` and `onMeasure` to keep
   the newest instance.
2. `getPosition()` → field scan for the variants object → `o()` for FEN.
3. `getFlipBoard()` and `getDependencies$cbview_release().t().getSquareSize()`
   for geometry.
4. A 750 ms poll while the view is alive.

Output shape:

```json
{
  "tag": "poll",
  "rect": {"left":0,"top":414,"right":1080,"bottom":1494,
           "width":1080,"height":1080},
  "squareSize": 135,
  "flip": false,
  "fen": "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
}
```

Status in this build: the hook was written and syntax-checked, but not executed
against a physical device from the build environment. The companion app does
not load or require it. Dynamic execution is an operator step on a rooted test
device.

### Coordinate map

`rect` is the board view on screen. The square grid is:

```text
screen x = rect.left + file * squareSize
screen y = rect.top  + (7 - rank) * squareSize   // White at bottom
```

When `flip` is true the mapping becomes:

```text
screen x = rect.left + (7 - file) * squareSize
screen y = rect.top  + rank * squareSize
```

Square names still refer to the real board: `a8` is the top-left when White
is at the bottom. The overlay uses the same `Quad.centerOfSquare()` mapping as
the detector, so arrow endpoints and detected cells share one coordinate
source.

## 3. Chessis 22.3 — reference only

| Field | Value |
|---|---|
| Package | `com.chessimprovement.chessis` |
| Version | 22.3 (223) |
| minSdk / targetSdk | 21 / 36 |
| Engine libraries | `lib_sf13.so`, `lib_sf18.so`, `lib_sf19.so`, `lib_lc0.so`, `lib_fairy.so`, `lib_fairy_rules.so`, `lib_syzygy_bridge.so` |
| Assets | `opening_position_evals.bin`, `bot_opening_move_scores.bin` |

Observations used for architecture only:

- It ships Stockfish as native libraries and exposes several engine versions,
  which confirms the packaged-engine pattern used here.
- It is a standalone analysis app. It does not declare overlay or
  accessibility permissions, so its UI model is not reusable for an
  in-game assistant.
- No Chessis asset, model, string or resource is copied. The silhouettes in
  `cv/pieces` are the project's own 128×128 alpha shapes.

## 4. CV fallback design

The capture pipeline is the primary path and does not depend on REA hooks:

1. `MediaProjection` frame → full-screen `Bitmap`.
2. Palette mask for the five stock themes → largest square contour
   (`BoardDetector.autoQuad`). Manual corners bypass this step.
3. `getPerspectiveTransform` + `warpPerspective` to 512×512. The four corners
   are stored in screen space so the overlay arrow uses the same homography
   source conceptually (bilinear on the quad).
4. 8×8 cells at 64 px; each cell centre crop is scaled to 32×32.
5. Background colour is sampled from the four cell corners, then a
   colour-distance mask isolates the piece. 12 alpha silhouettes are matched
   by IoU with a brightness gate.
6. Orientation: the visual bottom two ranks are inspected; Black pieces there
   mean the board is flipped.
7. FEN built with side to move from the turn state. Castling and en passant
   are `-` because the vision path has no history; this prevents illegal
   castling suggestions at the cost of not suggesting a legal castle. The
   Frida path returns the exact FEN when available.

Read rejection: `Fen.plausible()` requires exactly one king per side, at most
15 non-king pieces per side and at most 8 pawns per side. A frame that fails is
dropped rather than sent to Stockfish.

## 5. Resource IDs kept for future hooks

| Purpose | Resource | ID |
|---|---|---|
| Board layout | `layout/content_chessboard` | `0x7f0e0193` |
| Board view id | `id/...` in that layout | `0x7f0b01f8` |
| Arrow green | `color/board_highlighted_arrow_green` | `0x7f060048` |
| Board light | `color/chessboard_fallback_white_square_bg` | `0x7f060072` |
| Board dark | `color/chessboard_fallback_black_square_bg` | `0x7f060071` |

If a future version changes the board class name, search the dex for
`ChessBoardView` and `variants.e` again; the field names are R8-renamed but the
`getPosition()` and `o()` symbols have survived multiple releases.
