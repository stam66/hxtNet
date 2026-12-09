#!/bin/bash
# Runs the headless checks against a local test server (test/server.py).
# Exits non-zero if a check fails.  Needs python3.
#   ./build.sh && ./test/run.sh
#   ./test/run.sh tsnet        the checks of the tsNet layer (src/tsnet.hyperxtalkscript)
#   ./test/run.sh sftp         SFTP and FTPS against a public test server (needs the internet)
#   ./test/run.sh sshkeys      SFTP with key files, and SCP, against the server of test/sshd/run.sh
#   ./test/run.sh build_demo   rebuild demo/hxtNetTest.hyperxtalk from its script file
#   ./test/run.sh demo         open that stack off screen, press its buttons, snapshot it
#                              (build/test/demo.log, demo.png; needs the internet)
# The engine is HXT_ENGINE, or the development engine of a HyperXTalk
# checkout on a Mac (HXT=..., default ~/Developer/HyperXTalk).
cd "$(dirname "$0")/.."
HXT=${HXT:-$HOME/Developer/HyperXTalk}
ENGINE=${HXT_ENGINE:-$HXT/_build/mac/Release/HyperXTalk.app/Contents/MacOS/HyperXTalk}
# Under Git Bash on Windows the engine needs C:/... paths, which pwd -W gives.
ROOT=$(pwd -W 2> /dev/null || pwd)
SCRIPT=headless
LOG=headless
if [ "$1" = build_demo ]; then SCRIPT=build_demo; LOG=build_demo; rm -f demo/hxtNetTest.hyperxtalk; fi
if [ "$1" = demo ]; then SCRIPT=demo_check; LOG=demo; fi
if [ "$1" = tsnet ]; then SCRIPT=tsnet; LOG=tsnet; fi
if [ "$1" = sftp ]; then SCRIPT=sftp; LOG=sftp; fi
if [ "$1" = sshkeys ]; then SCRIPT=sshkeys; LOG=sshkeys; fi
mkdir -p build/test
rm -f "build/test/$LOG.log" build/test/port

rm -rf build/test/ftproot
mkdir -p build/test/ftproot/sub
printf 'ftp file contents' > build/test/ftproot/sub/hello.txt
export HXTNET_FTPROOT="$ROOT/build/test/ftproot"
${PYTHON:-python3} test/server.py > build/test/port &
server=$!
trap 'kill $server 2> /dev/null' EXIT
for i in $(seq 300); do [ "$(wc -l < build/test/port)" -ge 3 ] && break; sleep 0.1; done
if [ "$(wc -l < build/test/port)" -lt 3 ]; then echo "FAILED: the test server did not start"; exit 1; fi
export HXTNET_BASE="http://127.0.0.1:$(head -1 build/test/port)"
export HXTNET_FTP="127.0.0.1:$(sed -n 2p build/test/port)"
export HXTNET_MAIL="127.0.0.1:$(sed -n 3p build/test/port)"
export HXTNET_PKG="$ROOT/build/com.hyperxtalk.library.net"
export HXTNET_OUT="$ROOT/build/test"
export HXTNET_ROOT="$ROOT"

# A script error leaves a -ui engine hanging, so give it a time limit.
"$ENGINE" -ui "$ROOT/test/$SCRIPT.hyperxtalkscript" &
pid=$!
( sleep 90; kill -9 $pid 2> /dev/null ) &
guard=$!
wait $pid 2> /dev/null
echo "engine exit: $?"
{ kill $guard; wait $guard; } 2> /dev/null
cat "build/test/$LOG.log" 2> /dev/null
if ! grep -q "^END" "build/test/$LOG.log" 2> /dev/null; then echo "FAILED: the run did not finish"; exit 1; fi
if grep -q "^FAIL\|^ERROR\|COMPILE ERROR\|   FAIL" "build/test/$LOG.log"; then echo "FAILED"; exit 1; fi
