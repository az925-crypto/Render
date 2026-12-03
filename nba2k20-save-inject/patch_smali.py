#!/usr/bin/env python3
"""Inject the save-installer into the baksmali output of classes2.dex.

Two changes are made:
  1. Add pers/shengsheng/windowmod/SaveInstaller.smali
  2. Call SaveInstaller.install(context) from
     bin.mt.file.content.MTDataFilesProvider.onCreate()

MTDataFilesProvider is declared in AndroidManifest.xml as a DocumentsProvider,
so its onCreate() runs at every process start, before Application.onCreate().
That makes it a reliable hook that does not require touching the big
classes.dex at all.
"""
import os
import sys

PROVIDER = "bin/mt/file/content/MTDataFilesProvider.smali"
INSTALLER = "pers/shengsheng/windowmod/SaveInstaller.smali"

ON_CREATE_OLD = """.method public final onCreate()Z
    .registers 2

    const/4 v0, 0x1

    return v0
.end method"""

ON_CREATE_NEW = """.method public final onCreate()Z
    .registers 2

    invoke-virtual {p0}, Lbin/mt/file/content/MTDataFilesProvider;->getContext()Landroid/content/Context;
    move-result-object v0

    invoke-static {v0}, Lpers/shengsheng/windowmod/SaveInstaller;->install(Landroid/content/Context;)V

    const/4 v0, 0x1

    return v0
.end method"""


def replace_method(path, name, new_body):
    with open(path, "r", encoding="utf-8") as fh:
        text = fh.read()
    start = text.find(".method " + name)
    if start < 0:
        raise SystemExit("method not found in %s: %s" % (path, name))
    end = text.find(".end method", start)
    if end < 0:
        raise SystemExit("method end not found in %s: %s" % (path, name))
    end += len(".end method")
    return text[:start] + new_body + text[end:]


def main():
    if len(sys.argv) != 2:
        raise SystemExit("usage: patch_smali.py <baksmali-output-dir>")
    root = sys.argv[1]

    provider = os.path.join(root, PROVIDER)
    patched = replace_method(provider, "public final onCreate()Z", ON_CREATE_NEW)
    with open(provider, "w", encoding="utf-8") as fh:
        fh.write(patched)
    print("patched %s" % PROVIDER)

    here = os.path.dirname(os.path.abspath(__file__))
    extras = [
        ("SaveInstaller.smali", INSTALLER),
        ("pers/shengsheng/windowmod/AutoFix.smali", "pers/shengsheng/windowmod/AutoFix.smali"),
        ("pers/shengsheng/windowmod/AutoFix$1.smali", "pers/shengsheng/windowmod/AutoFix$1.smali"),
    ]
    for src_rel, dest_rel in extras:
        with open(os.path.join(here, "smali", src_rel), "r", encoding="utf-8") as fh:
            text = fh.read()
        dest = os.path.join(root, dest_rel)
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        with open(dest, "w", encoding="utf-8") as fh:
            fh.write(text)
        print("added %s" % dest_rel)


if __name__ == "__main__":
    main()
