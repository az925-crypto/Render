# Signing material (public on purpose)

These files are the release key for the patched app:

| File | Contents |
|---|---|
| `chesscom-mod.key.pem` | PKCS#8 RSA-2048 private key, unencrypted |
| `chesscom-mod.cert.pem` | self-signed SHA-256 certificate, valid to 2056 |
| `chesscom-mod.pub.pem` | SubjectPublicKeyInfo |

The key must stay public: every copy of the mod has to be signed with the same
certificate to install over an earlier patched build, and the patcher runs on
users' devices without a secret store. It is unrelated to Google or chess.com.
A consequence is that anyone can sign a modified build; only install output you
produced yourself.

The certificate DN is `C=ID, O=az925-crypto, CN=Chess.com Mod Patcher`.
Certificate SHA-256:
`DE:7A:4F:E0:42:18:21:86:D7:E7:6E:4C:43:D7:8D:B4:3D:72:AB:13:F3:7A:95:49:B2:68:C3:EC:37:54:F4:7E`.

`apksign.py` reads the PEM directly; no JKS, password or Java is needed.
