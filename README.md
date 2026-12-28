# fennec-focus

Firefox Klar built from source, meant for F-Droid. **Work in progress: nothing is published yet.** The app name, application ID and icon are placeholders.

從原始碼編譯 Firefox Klar，目標是上架 F-Droid。**還在開發，尚未發佈。** 名稱、包名和圖示都是暫定的。

## How it works

- `fennecbuild/`: [relan's Fennec scripts](https://gitlab.com/relan/fennecbuild), a submodule that is not modified. They replace proprietary libraries and build LLVM, GeckoView and the other components.
- `prebuild.sh`, `build.sh`: run those scripts, then build Klar instead of Fenix.
- `patches/`, `branding/`: the changes to Klar itself.
- `fdroid/recipe.yml`: draft of the F-Droid recipe.

## Before publishing

- [ ] Choose the final name and application ID (`branding/app.conf`) and icon (`branding/res/`)
- [ ] Replace the remaining "Firefox" and "Mozilla" texts, in all languages
- [ ] Review the Mozilla services that the app connects to
- [ ] Run F-Droid's scanner on the sources and the APK

## Licenses

Based on [fennecbuild](https://gitlab.com/relan/fennecbuild) by relan and contributors. `patches/klar-liberate.patch` was taken from its `klar` branch.

- Scripts: AGPL-3.0-or-later
- Patches: same license as the files they modify (MPL-2.0 or Apache-2.0)
- Artwork: MPL-2.0

Not affiliated with or endorsed by Mozilla.
