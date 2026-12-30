#!/bin/zsh
# Builds Open Player.
#   scripts/build.sh            Debug build, linked against Homebrew's libmpv
#   scripts/build.sh release    Release build with libmpv and its libraries copied into the app,
#                               so it keeps working when Homebrew updates or removes mpv, packed
#                               as a .zip and a .dmg
set -euo pipefail
cd "$(dirname "$0")/.."

for tool in xcodegen mpv; do
  command -v $tool >/dev/null || { echo "Missing $tool: brew install $tool"; exit 1; }
done

config=Debug
[[ "${1:-}" == "release" ]] && config=Release

# The speech engine is optional while developing (the app hides its buttons without it), but every
# release has it.
if ! scripts/build-speech.sh; then
  [[ $config == Release ]] && exit 1
  echo "Continuing without generated subtitles"
fi

xcodegen generate --quiet
# Built apps live in folders ending in ".noindex", which Spotlight skips; otherwise every built
# copy shows up as another Open Player in Launchpad and the app list.
mkdir -p build
actions=(build)
[[ $config == Release ]] && actions=(clean build)
xcodebuild -project OpenPlayer.xcodeproj -scheme OpenPlayer -configuration $config \
  -derivedDataPath build/DerivedData.noindex "${actions[@]}" | grep -E "error:|warning: .*swift|BUILD" || true

app="build/DerivedData.noindex/Build/Products/$config/Open Player.app"
[[ -d "$app" ]] || { echo "Build failed"; exit 1; }
# Keep build outputs out of Launch Services, so opening a video always uses the installed app
# instead of a copy that the next build replaces.
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
unregister() { "$lsregister" -u "$1" 2>/dev/null || true; }
unregister "$app"

engine=build/speech.noindex/open-player-listen
if [[ -x $engine ]]; then
  mkdir -p "$app/Contents/Helpers"
  cp "$engine" "$app/Contents/Helpers/"
  cp build/speech.noindex/tinyasr/LICENSE "$app/Contents/Resources/TinyASR License.txt"
  [[ $config == Debug ]] && codesign --force --deep --sign - "$app" 2>/dev/null
fi

if [[ $config == Release ]]; then
  command -v dylibbundler >/dev/null || { echo "Missing dylibbundler: brew install dylibbundler"; exit 1; }
  # Bundle into a copy so the Xcode build output stays untouched.
  rm -rf "build/app.noindex"
  mkdir -p "build/app.noindex"
  cp -R "$app" "build/app.noindex/Open Player.app"
  app="build/app.noindex/Open Player.app"
  # dylibbundler empties Frameworks first; keep Sparkle (already embedded by Xcode) out of its way.
  sparkle=$(mktemp -d)
  mv "$app/Contents/Frameworks/Sparkle.framework" "$sparkle/"
  dylibbundler -od -b -x "$app/Contents/MacOS/Open Player" -d "$app/Contents/Frameworks" \
    -p @executable_path/../Frameworks/ </dev/null >/dev/null
  mv "$sparkle/Sparkle.framework" "$app/Contents/Frameworks/"
  rmdir "$sparkle"
  # dylibbundler can add the same rpath twice, which dyld refuses to load.
  for bin in "$app/Contents/MacOS/Open Player" "$app/Contents/Frameworks/"*.dylib; do
    for rpath in "@executable_path/../Frameworks/" "@executable_path/../Frameworks"; do
      while (( $(otool -l "$bin" | grep -c "path $rpath (") > 1 )); do
        install_name_tool -delete_rpath "$rpath" "$bin" 2>/dev/null
      done
    done
  done
  # Bundled Homebrew libraries only run on the macOS they were built for; say so in Info.plist
  # so older systems show a clear "requires macOS …" message instead of crashing.
  minos=$(for f in "$app/Contents/MacOS/Open Player" "$app/Contents/Frameworks/"*.dylib; do
    otool -l "$f" | awk '/LC_BUILD_VERSION/{f=1} f&&/minos/{print $2; f=0}'
  done | sort -V | tail -1)
  /usr/libexec/PlistBuddy -c "Set :LSMinimumSystemVersion $minos" "$app/Contents/Info.plist"
  # A fixed signing identity keeps the app's identity the same across updates, so macOS keeps
  # the folder permissions people granted (with ad-hoc signing every build is a new app to it,
  # and opening files could wait on a permission answer). Self-signed is enough for that.
  identity="${SIGN_IDENTITY:-Open Player Code Signing}"
  if ! security find-identity -p codesigning | grep -q "\"$identity\""; then
    echo "warning: signing identity \"$identity\" not found, signing ad-hoc (folder permissions reset with every update)"
    identity=-
  fi
  codesign --force --sign "$identity" "$app/Contents/Helpers/open-player-listen"
  codesign --force --deep --sign "$identity" "$app"
  unregister "$app"

  version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$app/Contents/Info.plist")
  zip="build/Open-Player-$version-macOS-arm64.zip"
  rm -f "$zip"
  ditto -c -k --sequesterRsrc --keepParent "$app" "$zip"

  # Disk image: the app plus an Applications shortcut to drag it onto.
  dmg="build/Open-Player-$version-macOS-arm64.dmg"
  stage=$(mktemp -d)
  ditto "$app" "$stage/Open Player.app"
  ln -s /Applications "$stage/Applications"
  rm -f "$dmg"
  hdiutil create -quiet -volname "Open Player" -srcfolder "$stage" -fs APFS -format ULFO "$dmg"
  rm -rf "${stage:?}"
  codesign --force --sign - "$dmg"
  echo "Built $app ($(du -sh "$app" | cut -f1), needs macOS $minos+), $zip ($(du -h "$zip" | cut -f1)) and $dmg ($(du -h "$dmg" | cut -f1))."
else
  echo "Built $app"
fi
