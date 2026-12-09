#!/bin/bash
# Makes build/hxtNet-test-kit (and .zip): the test stack with the built
# library beside it, to copy to any Mac, Windows or Linux machine.  Open
# hxtNetTest.hyperxtalk in HyperXTalk there and click Quick check.
#   ./build.sh && ./tools/make-kit.sh
set -e
cd "$(dirname "$0")/.."
KIND=com.hyperxtalk.library.net
KIT=build/hxtNet-test-kit
[ -f "build/$KIND/module.lcm" ] || { echo "run ./build.sh first"; exit 1; }
rm -rf "$KIT" "$KIT.zip"
mkdir -p "$KIT"
cp demo/hxtNetTest.hyperxtalk "$KIT/"
cp -R "build/$KIND" "$KIT/"
cp "build/$KIND.lce" "$KIT/"
cp src/tsnet.hyperxtalkscript "$KIT/"
cat > "$KIT/README.txt" <<'TXT'
hxtNet test kit
===============

1. Keep this folder together and open hxtNetTest.hyperxtalk in HyperXTalk.
   The stack loads the hxtNet library from the folder beside it; nothing needs
   installing.
2. Click "Quick check".  It makes seven requests (an HTTPS page, a refused
   connection, five at once) and the log ends with
   "Quick check: ALL PASSED" or says what failed.  It needs the internet.
3. To try your own request: choose the method, type the URL, add headers
   and a body if wanted, and click Send.  The tick counter keeps counting
   while requests run, which shows that nothing is blocked.

On Windows, copy the folder to a local disk first (not a shared or network
folder).  On Linux the library uses the system's libcurl.so.4 (package
libcurl4 on Debian and Ubuntu, curl on Arch).

The .lce is the same library as an installable extension, for the
Extension Manager.

Install the .lce with the Extension Manager to have the library's handlers
in the Dictionary.

tsnet.hyperxtalkscript has tsNet's handlers (tsNetGet, tsNetPostSync and
the rest), carried out by this library.  With the library loaded:
   start using stack "<this folder>/tsnet.hyperxtalkscript"
TXT
(cd build && zip -qr hxtNet-test-kit.zip hxtNet-test-kit)
ls -la "$KIT.zip"
find "$KIT" -type f | sort
