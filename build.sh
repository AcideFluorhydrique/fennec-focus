#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# Usage: ./build.sh [all|toolchain|app]
#
# Runs relan's Fennec build.sh (fennecbuild/) with its last step changed from
# Fenix to Klar. "toolchain" (LLVM and the WASI sysroot) and "app" (the rest)
# are the two halves of "all": GitHub's jobs stop after 6 hours.

set -euo pipefail

here=$(dirname "$(realpath "$0")")
part=${1:-all}

# The result has to be next to paths.sh, which build.sh reads from its own folder.
python3 - "$part" "$here/fennecbuild/build.sh" "$here/fennecbuild/build-klar.sh" <<'PY'
import sys
part, src, dst = sys.argv[1:]
text = open(src, encoding="utf-8").read()

def once(needle):
    if text.count(needle) != 1:
        sys.exit(f"{src}: expected one {needle!r}, found {text.count(needle)}")
    return text.index(needle)

fenix = 'pushd "$fenix"\ngradle assembleRelease\npopd\n'
once(fenix)
text = text.replace(
    fenix,
    'pushd "$mozilla_release/mobile/android/focus-android"\n'
    "gradle -PdisableDebugSigning assembleKlarRelease\npopd\n",
)
llvm, microg = once("# Build LLVM\n"), once("# Build microG libraries\n")
if part == "toolchain":
    text = text[:microg]
elif part == "app":
    text = text[:llvm] + text[microg:]
elif part != "all":
    sys.exit(f"unknown part: {part}")
open(dst, "w", encoding="utf-8").write(text)
PY
bash "$here/fennecbuild/build-klar.sh"
