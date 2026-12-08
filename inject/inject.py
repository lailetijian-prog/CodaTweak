#!/usr/bin/env python3
"""Inject CodaTweak.dylib into the official Coda IPA and add Settings.bundle.

Runs on Linux (this VM) using LIEF — the macOS tools insert_dylib/optool
do the same thing (add one LC_LOAD_DYLIB) but do not run on Linux.
LIEF was validated against the official 0.1.6-beta1 binary: it adds the
load command, keeps the rpath, and preserves the full symtab and all
PlayerService addresses.

Usage:
  python3 inject.py <official-ipa> <dylib> <output-ipa>
    [--settings-bundle DIR]   (default: ../Settings.bundle)

The output IPA is UNSIGNED (the original is unsigned too). Install it
with AltStore/SideStore, which re-sign the whole bundle (app + dylib)
with the user's own Apple ID.

The official IPA is never uploaded anywhere; this only reads it locally.
"""
import os
import shutil
import subprocess
import sys
import tempfile
import zipfile

DYLIB_LOAD_PATH = "@executable_path/Frameworks/CodaTweak.dylib"
DYLIB_NAME = "CodaTweak.dylib"


def run(cmd, **kw):
    print("+", " ".join(cmd))
    subprocess.run(cmd, check=True, **kw)


def main():
    if len(sys.argv) < 4:
        print(__doc__)
        sys.exit(2)
    ipa_path, dylib_path, out_path = sys.argv[1:4]
    settings_bundle = None
    if "--settings-bundle" in sys.argv:
        settings_bundle = sys.argv[sys.argv.index("--settings-bundle") + 1]
    else:
        settings_bundle = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                       "..", "Settings.bundle")

    for p, what in [(ipa_path, "IPA"), (dylib_path, "dylib"), (settings_bundle, "Settings.bundle")]:
        if not os.path.exists(p):
            print("missing %s: %s" % (what, p))
            sys.exit(1)

    tmp = tempfile.mkdtemp(prefix="coda-inject-")
    try:
        # 1. Unzip the official IPA.
        with zipfile.ZipFile(ipa_path) as z:
            z.extractall(tmp)
        app_dir = os.path.join(tmp, "Payload", "CodaIOS.app")
        binary = os.path.join(app_dir, "CodaIOS")
        assert os.path.isfile(binary), "CodaIOS binary not found in IPA"

        # 2. Drop the dylib into Frameworks/.
        fw_dir = os.path.join(app_dir, "Frameworks")
        os.makedirs(fw_dir, exist_ok=True)
        shutil.copy2(dylib_path, os.path.join(fw_dir, DYLIB_NAME))
        os.chmod(os.path.join(fw_dir, DYLIB_NAME), 0o755)

        # 3. Add Settings.bundle (system Settings -> Coda -> bottom bar style).
        dest_bundle = os.path.join(app_dir, "Settings.bundle")
        if os.path.exists(dest_bundle):
            shutil.rmtree(dest_bundle)
        shutil.copytree(settings_bundle, dest_bundle)

        # 4. Add LC_LOAD_DYLIB to the main executable (LIEF).
        import lief
        macho = lief.parse(binary)
        existing = [c.name for c in macho.commands
                    if c.command == lief.MachO.LoadCommand.TYPE.LOAD_DYLIB]
        if DYLIB_LOAD_PATH not in existing:
            macho.add_library(DYLIB_LOAD_PATH)
            macho.write(binary)
            print("added LC_LOAD_DYLIB:", DYLIB_LOAD_PATH)
        else:
            print("LC_LOAD_DYLIB already present, skipping")

        # 5. Re-zip as the output IPA (keep the same layout).
        out_path = os.path.abspath(out_path)
        if os.path.exists(out_path):
            os.remove(out_path)
        with zipfile.ZipFile(out_path, "w", zipfile.ZIP_DEFLATED) as z:
            for root, dirs, files in os.walk(tmp):
                for name in files:
                    full = os.path.join(root, name)
                    arc = os.path.relpath(full, tmp)
                    z.write(full, arc)
        print("wrote:", out_path, os.path.getsize(out_path), "bytes")

        # 6. Verify the output.
        import struct
        with zipfile.ZipFile(out_path) as z:
            names = z.namelist()
        assert "Payload/CodaIOS.app/Frameworks/CodaTweak.dylib" in names, "dylib missing in IPA"
        assert "Payload/CodaIOS.app/Settings.bundle/Root.plist" in names, "Settings.bundle missing"
        print("verify: dylib + Settings.bundle present in IPA")

        verify_dir = tempfile.mkdtemp(prefix="coda-verify-")
        with zipfile.ZipFile(out_path) as z:
            z.extract("Payload/CodaIOS.app/CodaIOS", verify_dir)
        macho2 = lief.parse(os.path.join(verify_dir, "Payload/CodaIOS.app/CodaIOS"))
        names2 = [c.name for c in macho2.commands
                  if c.command == lief.MachO.LoadCommand.TYPE.LOAD_DYLIB]
        assert DYLIB_LOAD_PATH in names2, "LC_LOAD_DYLIB missing after re-zip"
        print("verify: LC_LOAD_DYLIB present in output binary")
        shutil.rmtree(verify_dir, ignore_errors=True)
        print("INJECT OK:", out_path)
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    main()
