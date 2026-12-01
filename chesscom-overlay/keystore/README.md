# Release signing key

`chesscom-overlay.jks` is the **public** signing key for this sideload-only
app. It is committed on purpose so every GitHub Actions build produces an APK
with the same signature, and users can install a newer build over an older one
without uninstalling.

| Field | Value |
|---|---|
| Keystore | `chesscom-overlay.jks` (JKS) |
| Alias | `chesscom-overlay` |
| Store password | `chesscom-overlay` |
| Key password | `chesscom-overlay` |
| Key | RSA 2048 |
| Valid until | 2054-04-18 |
| SHA-256 | `7F:26:53:D0:9D:AA:0E:63:AD:1D:45:F2:18:92:D3:B3:F7:8F:D7:AB:05:6D:10:49:C6:22:F2:48:21:6A:C7:B9` |

## Why commit a key?

The app has no `INTERNET` permission, no accounts and no user data. The release
page is a convenience for sideloading an analysis tool, not a Play Store
distribution. A stable public key is more useful than a secret key that would
break updates whenever CI rotated it.

This key provides **no security**. Anyone can sign an APK that Android accepts
as an update to this package. Only install builds from this repository's
Releases page.

## Rules

- Do not reuse this key for any other app.
- Do not add a private/Play Store key to the repository.
- If the key is ever replaced, bump `versionName`, keep the old APK available,
  and tell users to uninstall before installing the new signature.
- Verify a downloaded APK with:

```bash
apksigner verify --print-certs app-release.apk
```

The certificate SHA-256 must match the value above.
