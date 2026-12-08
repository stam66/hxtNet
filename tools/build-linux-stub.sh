#!/bin/bash
# Builds third_party/linux-x64/libcurl.so: a shared library with no code in
# it, only a dependency on libcurl.so.4.  The engine loads it from the
# extension's code folder under the name the binding uses ("libcurl"), which
# brings in the system's libcurl.so.4; the curl functions are then found
# through it.  Needs Docker.  The result is committed, so this only has to
# be run again to change how the stub is built.
set -e
cd "$(dirname "$0")/.."
docker run --rm --platform linux/amd64 -v "$PWD/third_party/linux-x64":/out ubuntu:24.04 bash -c '
  set -e
  apt-get update -qq > /dev/null
  apt-get install -y -qq gcc libc6-dev libcurl4t64 binutils > /dev/null
  echo "" > /tmp/stub.c
  gcc -shared -fPIC -o /out/libcurl.so /tmp/stub.c -Wl,--no-as-needed -l:libcurl.so.4 -Wl,-soname,hxtnet-libcurl-stub.so
  readelf -d /out/libcurl.so | grep -E "NEEDED|SONAME"
  ls -la /out/libcurl.so'
