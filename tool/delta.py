"""Create or verify a BSDIFF40 patch for the Android updater."""
from pathlib import Path
import sys
import bsdiff4

base, target, output = map(Path, sys.argv[1:])
old, new = base.read_bytes(), target.read_bytes()
patch = output.read_bytes() if output.is_file() else None
try:
    valid = patch and bsdiff4.patch(old, patch) == new
except (ValueError, RuntimeError):
    valid = False
if not valid:
    patch = bsdiff4.diff(old, new)
    if bsdiff4.patch(old, patch) != new:
        raise RuntimeError("Patch reconstruction failed")
    output.write_bytes(patch)
print(f"Verified {len(patch):,} byte patch, {100 * len(patch)/len(new):.1f}% of APK")
