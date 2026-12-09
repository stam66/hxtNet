#!/bin/bash
# Compiles src/net.lcb into build/com.hyperxtalk.library.net and zips it as
# a .lce.  The module is bytecode, the same file on every platform.  Native
# code goes in code/<processor>-<platform>, where the engine looks for the
# library the bindings name ("libcurl"):
#   macOS    a libcurl with SFTP (third_party/mac-arm64/libcurl.dylib, see
#            tools/build-mac-libcurl.sh); without it the system's is used
#   Linux    a stub that pulls in the system's libcurl.so.4
#            (third_party/linux-x64/libcurl.so, see tools/build-linux-stub.sh)
#   Windows  a real libcurl (third_party/win-x64/libcurl.dll), if present
#
# api.lcdoc, the Dictionary's entries, is made from the doc comments.
#
#   HXT=/path/to/HyperXTalk ./build.sh
# or name the pieces: HXT_LCC (lc-compile), HXT_LCI (its interface files),
# HXT_ENGINE (an engine to run headless) and HXT_DOCS_PARSER
# (revdocsparser.livecodescript).
set -e
cd "$(dirname "$0")"
HXT=${HXT:-$HOME/Developer/HyperXTalk}
LCC=${HXT_LCC:-$HXT/_build/mac/Release/lc-compile}
LCI=${HXT_LCI:-$HXT/_build/mac/Release/modules/lci}
KIND=com.hyperxtalk.library.net
PKG=build/$KIND
mkdir -p "$PKG"
"$LCC" --modulepath build --modulepath "$LCI" \
  --manifest "$PKG/manifest.xml" --output "$PKG/module.lcm" src/net.lcb
copy_lib() {
  if [ -f "third_party/$1" ]; then
    mkdir -p "$PKG/code/$2"
    cp -f "third_party/$1" "$PKG/code/$2/$3"
  else
    echo "note: third_party/$1 is missing, so the extension has no code for $2"
  fi
}
# The Dictionary's entries: api.lcdoc, made from the doc comments by the
# IDE's docs parser in a headless engine.  An installed extension with no
# api.lcdoc has no entries in the Dictionary.
ENGINE=${HXT_ENGINE:-$HXT/_build/mac/Release/HyperXTalk.app/Contents/MacOS/HyperXTalk}
PARSER=${HXT_DOCS_PARSER:-$HXT/ide-support/revdocsparser.livecodescript}
make_docs() {
  rm -f "$2"
  HXTNET_DOCS_PARSER="$PARSER" HXTNET_DOCS_SOURCE="$PWD/$1" HXTNET_DOCS_OUT="$PWD/$2" \
    "$ENGINE" -ui "$PWD/tools/make-docs.hyperxtalkscript" &
  local pid=$!
  ( sleep 60; kill -9 $pid 2> /dev/null ) &
  local guard=$!
  wait $pid 2> /dev/null || true
  { kill $guard; wait $guard; } 2> /dev/null || true
  if ! grep -q '^Name:' "$2" 2> /dev/null; then echo "FAILED: no api.lcdoc was made from $1"; exit 1; fi
  echo "$2: $(grep -c '^Name:' "$2") entries"
}
make_docs src/net.lcb "$PKG/api.lcdoc"
rm -rf "$PKG/code" "$PKG/resources"
# The certificate authorities to trust on Windows (see third_party/ca).
mkdir -p "$PKG/resources"
cp -f third_party/ca/cacert.pem "$PKG/resources/cacert.pem"
copy_lib mac-arm64/libcurl.dylib arm64-mac libcurl.dylib
copy_lib linux-x64/libcurl.so x86_64-linux libcurl.so
copy_lib linux-arm64/libcurl.so arm64-linux libcurl.so
copy_lib win-x64/libcurl.dll x86_64-win32 libcurl.dll
if command -v zip > /dev/null; then
  rm -f "build/$KIND.lce"
  (cd "$PKG" && zip -qr "../$KIND.lce" manifest.xml module.lcm api.lcdoc code resources)
fi
echo "built $PKG"
