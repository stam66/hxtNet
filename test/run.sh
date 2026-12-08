#!/bin/bash
# Runs the headless checks against a local test server (test/server.py).
# Exits non-zero if a check fails.  Needs python3.
#   ./build.sh && ./test/run.sh
# The engine is HXT_ENGINE, or the development engine of a HyperXTalk
# checkout on a Mac (HXT=..., default ~/Developer/HyperXTalk).
cd "$(dirname "$0")/.."
HXT=${HXT:-$HOME/Developer/HyperXTalk}
ENGINE=${HXT_ENGINE:-$HXT/_build/mac/Release/HyperXTalk.app/Contents/MacOS/HyperXTalk}
# Under Git Bash on Windows the engine needs C:/... paths, which pwd -W gives.
ROOT=$(pwd -W 2> /dev/null || pwd)
mkdir -p build/test
rm -f build/test/headless.log build/test/port

${PYTHON:-python3} test/server.py > build/test/port &
server=$!
trap 'kill $server 2> /dev/null' EXIT
for i in $(seq 50); do [ -s build/test/port ] && break; sleep 0.1; done
export HXTNET_BASE="http://127.0.0.1:$(head -1 build/test/port)"
export HXTNET_PKG="$ROOT/build/com.hyperxtalk.library.net"
export HXTNET_OUT="$ROOT/build/test"

# A script error leaves a -ui engine hanging, so give it a time limit.
"$ENGINE" -ui "$ROOT/test/headless.hyperxtalkscript" &
pid=$!
( sleep 90; kill -9 $pid 2> /dev/null ) &
guard=$!
wait $pid 2> /dev/null
echo "engine exit: $?"
{ kill $guard; wait $guard; } 2> /dev/null
cat build/test/headless.log 2> /dev/null
if ! grep -q "^END" build/test/headless.log 2> /dev/null; then echo "FAILED: the run did not finish"; exit 1; fi
if grep -q "^FAIL\|^ERROR" build/test/headless.log; then echo "FAILED"; exit 1; fi
