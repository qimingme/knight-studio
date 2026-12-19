#!/bin/sh
set -eu
cd "$PROJECT_DIR/.."
prepare() {
  file="engine/macos/$1"
  if [ ! -s "$file" ]; then
    work=$(mktemp -d)
    mkdir -p engine/macos
    curl -fL --retry 3 "https://github.com/official-stockfish/Stockfish/releases/download/sf_18/stockfish-macos-$2.tar" -o "$work/package.tar"
    echo "$3  $work/package.tar" | shasum -a 256 -c -
    tar xf "$work/package.tar" -C "$work"
    install -m 755 "$work/stockfish/stockfish-macos-$2" "$file"
  fi
}
prepare arm64 m1-apple-silicon 4d77c4aa3ad9bd1ea8111f2ac5a4620fe7ebf998d6893bf828d49ccd579c8cb0
prepare x86_64 x86-64 e7d7a2bca13915419d41ac6cb8cedb123dd2ba1c39a22c574df7a2aa3f526592
out="$TARGET_BUILD_DIR/$EXECUTABLE_FOLDER_PATH/stockfish"
lipo -create engine/macos/arm64 engine/macos/x86_64 -output "$out"
chmod 755 "$out"
codesign --force --sign "${EXPANDED_CODE_SIGN_IDENTITY:--}" --entitlements macos/Stockfish.entitlements "$out"
