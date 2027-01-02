#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# Usage: container.sh toolchain|app   (as root, in F-Droid's buildserver image)
#
# Lays the sources out as fdroid build does (/home/vagrant/build/app and
# /home/vagrant/build/srclib), runs the recipe's sudo: commands, then
# prebuild.sh and one half of build.sh as the vagrant user. The scripts are
# those of the fennecbuild branch $BRANCH at $FENNECBUILD.
#   /w/repo  this repository: the recipe
#   /w/tc    toolchain.tar.zst, written by "toolchain" and read by "app"
#   /w/out   the unsigned APK

set -euo pipefail
part=$1
export DEBIAN_FRONTEND=noninteractive
home=/home/vagrant
build=$home/build

log() { echo "==== $(date -u +%T) $* | free: $(df -h --output=avail $home | tail -1 | tr -d ' ')"; }

set +u
source /etc/profile.d/bsenv.sh
set -u
export ANDROID_HOME=${ANDROID_HOME:-/opt/android-sdk}

log "packages"
apt-get update -q
# What F-Droid's server has before the recipe's sudo: commands
apt-get install -y -q sudo zstd python3-yaml openjdk-21-jdk-headless > /dev/null
python3 - /w/repo/fdroid/recipe.yml /tmp <<'PY'
import sys, yaml
b = yaml.safe_load(open(sys.argv[1]))["Builds"][-1]
out = sys.argv[2]
open(out + "/sudo.sh", "w").write("set -eux\n" + "\n".join(b["sudo"]) + "\n")
open(out + "/srclibs", "w").write("".join(s.replace("@", " ") + "\n" for s in b["srclibs"]))
open(out + "/env", "w").write(f"VERSION={b['versionName']}\nCODE={b['versionCode']}\nNDK={b['ndk']}\n")
PY
source /tmp/env
bash /tmp/sudo.sh > /tmp/sudo.log 2>&1 || { tail -50 /tmp/sudo.log; exit 1; }

mkdir -p $build
git clone -q --depth 1 -b "$BRANCH" "$FENNECBUILD" $build/app
git -C $build/app log -1 --format='fennecbuild %H %s'
# GitHub's jobs stop after 6 hours: split build.sh before the microG libraries
python3 - "$part" $build/app/build.sh $build/app/build-part.sh <<'PY'
import sys
part, src, dst = sys.argv[1:]
text = open(src, encoding="utf-8").read()
llvm, microg = "# Build LLVM\n", "# Build microG libraries\n"
assert text.count(llvm) == text.count(microg) == 1, "build.sh has changed"
llvm, microg = text.index(llvm), text.index(microg)
text = {"toolchain": text[:microg], "app": text[:llvm] + text[microg:]}[part]
open(dst, "w", encoding="utf-8").write(text)
PY
chown -R vagrant: $build "$ANDROID_HOME"
path=$(sudo --user vagrant -i printenv PATH)
as_user() {
    sudo --user vagrant env HOME=$home PATH="$path" LANG=C.UTF-8 \
        ANDROID_HOME="$ANDROID_HOME" ANDROID_SDK="$ANDROID_HOME" ANDROID_SDK_ROOT="$ANDROID_HOME" \
        ANDROID_NDK="$ANDROID_HOME/ndk/$NDK" ANDROID_NDK_HOME="$ANDROID_HOME/ndk/$NDK" "$@"
}
as_user git -C $home/gradlew-fdroid pull -q || echo "gradlew-fdroid not updated"

log "sources"
as_user bash -euo pipefail -s "$build/srclib" <<'FETCH'
declare -A url=(
    [MozFennec]=https://github.com/mozilla-firefox/firefox
    [MozAppServices]=https://github.com/mozilla/application-services.git
    [MozGlean]=https://github.com/mozilla/glean.git
    [MozGleanAS]=https://github.com/mozilla/glean.git
    [UnifiedPushAC]=https://gitlab.com/ironfox-oss/unifiedpush-ac.git
    [gmscore]=https://github.com/microg/GmsCore.git
    [wasi-sdk]=https://github.com/WebAssembly/wasi-sdk.git
    [llvm]=https://github.com/llvm/llvm-project.git
    [llvm_android]=https://android.googlesource.com/toolchain/llvm_android.git
    [toolchain-utils]=https://android.googlesource.com/platform/external/toolchain-utils.git
)
retry() { for i in 1 2 3; do "$@" < /dev/null && return; sleep $((i * 15)); done; return 1; }
git config --global url.https://github.com/autotools-mirror/config.git.insteadOf https://git.savannah.gnu.org/git/config.git
while read -r name ref; do
    dir=$1/$name
    git init -q "$dir"
    git -C "$dir" remote add origin "${url[$name]}"
    if [[ $ref =~ ^[0-9a-f]{40}$ ]]; then
        retry git -C "$dir" fetch -q --depth 1 origin "$ref"
    else
        retry git -C "$dir" fetch -q --depth 1 origin "refs/tags/$ref:refs/tags/$ref"
    fi
    git -C "$dir" checkout -q FETCH_HEAD
    case $name in
        # Prepare: of their srclibs in fdroiddata
        MozAppServices | wasi-sdk) (cd "$dir" && retry git submodule update -q --init --depth 1) ;;
    esac
    echo "$name $(git -C "$dir" rev-parse HEAD)"
done < /tmp/srclibs
FETCH
as_user sdkmanager "ndk;$NDK" > /dev/null
[ -f "$ANDROID_HOME/ndk/$NDK/source.properties" ]

log "prebuild.sh"
cd $build/app
as_user ./prebuild.sh "$VERSION" "$CODE" klar

if [ "$part" = app ]; then
    zstd -dc /w/tc/toolchain.tar.zst | as_user tar -xf - -C $build
fi

log "build.sh $part"
as_user bash ./build-part.sh klar
log "build.sh $part finished"

if [ "$part" = toolchain ]; then
    tar -C $build -cf - srclib/llvm/build/stage1/clang srclib/wasi-sdk/build/sysroot/install \
        | zstd -q -T0 -10 -o /w/tc/toolchain.tar.zst
else
    cp -v $build/srclib/MozFennec/obj/gradle/build/mobile/android/focus-android/app/outputs/apk/klar/release/*-release-unsigned.apk /w/out/
fi
