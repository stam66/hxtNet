#!/bin/bash
# Builds third_party/mac-arm64/libcurl.dylib: a libcurl for macOS that has
# SFTP, which the system's does not.  One self-contained library: OpenSSL,
# libssh2 and nghttp2 are built from source and linked into it, and it
# depends on nothing but macOS itself (12.0 or later, Apple Silicon).
#
#   ./tools/build-mac-libcurl.sh
#
# Downloads the four source archives below into build/mac-libcurl (about
# 60 MB), checks each against its SHA-256, and takes 5 to 10 minutes.
# Needs Xcode's command line tools and perl.
set -e
cd "$(dirname "$0")/.."
ROOT=$PWD
WORK=$ROOT/build/mac-libcurl
DEPS=$WORK/deps
OUT=$ROOT/third_party/mac-arm64
JOBS=$(sysctl -n hw.ncpu)

export MACOSX_DEPLOYMENT_TARGET=12.0
ARCH=arm64
export CFLAGS="-arch $ARCH -mmacosx-version-min=12.0 -O2"
export LDFLAGS="-arch $ARCH -mmacosx-version-min=12.0"
# Nothing from Homebrew, MacPorts or the like is to be found by a configure.
export PATH=/usr/bin:/bin:/usr/sbin:/sbin

mkdir -p "$WORK/src" "$DEPS"
# Some configures will not run without pkg-config.  This one says it is
# there and knows of no packages, so that each library is found by the path
# it is given.
printf '#!/bin/sh\ncase "$1" in --atleast-pkgconfig-version|--version) echo 0.29; exit 0;; esac\nexit 1\n' > "$WORK/pkg-config"
chmod +x "$WORK/pkg-config"
export PKG_CONFIG=$WORK/pkg-config
cd "$WORK/src"

# name, URL, SHA-256
fetch() {
  if [ ! -f "$1" ]; then
    echo "downloading $1"
    curl -fsSL -o "$1.part" "$2"
    mv "$1.part" "$1"
  fi
  if [ "$(shasum -a 256 "$1" | cut -d' ' -f1)" != "$3" ]; then
    echo "$1 does not have the expected SHA-256"; exit 1
  fi
}
fetch openssl-3.5.10.tar.gz https://github.com/openssl/openssl/releases/download/openssl-3.5.10/openssl-3.5.10.tar.gz \
  809c73022dfbda5dc7c6c6908cb838d59cbbace61c02f4e6b5cbf0b3c456ca03
fetch nghttp2-1.71.0.tar.xz https://github.com/nghttp2/nghttp2/releases/download/v1.71.0/nghttp2-1.71.0.tar.xz \
  c0f55121d88650e4b9227aec28cebaf664d2417ca60fe70be0f8d38829f52116
fetch libssh2-1.11.1.tar.gz https://github.com/libssh2/libssh2/releases/download/libssh2-1.11.1/libssh2-1.11.1.tar.gz \
  d9ec76cbe34db98eec3539fe2c899d26b0c837cb3eb466a56b0f109cabf658f7
fetch curl-8.23.0.tar.xz https://github.com/curl/curl/releases/download/curl-8_23_0/curl-8.23.0.tar.xz \
  8dadd7d2536a314f982ad05a651b713f426bf7d02cc2c76cffb9796f2218e6c5

unpack() { rm -rf "$WORK/$1"; tar -xf "$WORK/src/$2" -C "$WORK"; }

if [ ! -f "$DEPS/lib/libssl.a" ]; then
  unpack openssl-3.5.10 openssl-3.5.10.tar.gz
  cd "$WORK/openssl-3.5.10"
  ./Configure darwin64-arm64-cc no-shared no-tests no-apps no-docs no-module no-engine \
    --prefix="$DEPS" --libdir=lib -mmacosx-version-min=12.0 > "$WORK/openssl-configure.log"
  make -j"$JOBS" build_libs > "$WORK/openssl-build.log" 2>&1
  make install_dev >> "$WORK/openssl-build.log" 2>&1
fi

if [ ! -f "$DEPS/lib/libnghttp2.a" ]; then
  unpack nghttp2-1.71.0 nghttp2-1.71.0.tar.xz
  cd "$WORK/nghttp2-1.71.0"
  ./configure --host=aarch64-apple-darwin --prefix="$DEPS" --enable-lib-only --disable-shared --enable-static \
    > "$WORK/nghttp2-configure.log" 2>&1
  make -j"$JOBS" install > "$WORK/nghttp2-build.log" 2>&1
fi

if [ ! -f "$DEPS/lib/libssh2.a" ]; then
  unpack libssh2-1.11.1 libssh2-1.11.1.tar.gz
  cd "$WORK/libssh2-1.11.1"
  ./configure --host=aarch64-apple-darwin --prefix="$DEPS" --disable-shared --enable-static \
    --with-crypto=openssl --with-libssl-prefix="$DEPS" --with-libz \
    --disable-examples-build --disable-docker-tests --disable-sshd-tests \
    > "$WORK/libssh2-configure.log" 2>&1
  make -j"$JOBS" install > "$WORK/libssh2-build.log" 2>&1
fi

unpack curl-8.23.0 curl-8.23.0.tar.xz
cd "$WORK/curl-8.23.0"
# With keychain trust, curl 8.23.0 never reuses a TLS 1.2 session, and an
# FTPS server that wants the data connection to reuse the control
# connection's session then cuts every transfer short.
patch -p1 -s < "$ROOT/tools/curl-sectrust-session.patch"
# Certificates are checked against the Mac's own trust settings (the
# keychain), so no list of authorities is built in.
./configure --host=aarch64-apple-darwin --prefix="$WORK/curl-install" \
  --enable-shared --disable-static \
  --with-openssl="$DEPS" --with-libssh2="$DEPS" --with-nghttp2="$DEPS" --with-zlib \
  --with-apple-sectrust --without-ca-bundle --without-ca-path \
  --without-libpsl --without-brotli --without-zstd --without-libidn2 --without-librtmp \
  --without-nghttp3 --without-ngtcp2 --without-libgsasl \
  --disable-ldap --disable-ldaps --disable-manual --disable-docs \
  > "$WORK/curl-configure.log" 2>&1
make -j"$JOBS" -C lib install > "$WORK/curl-build.log" 2>&1

mkdir -p "$OUT/licenses"
cp "$WORK/curl-install/lib/libcurl.4.dylib" "$OUT/libcurl.dylib"
chmod 644 "$OUT/libcurl.dylib"
install_name_tool -id libcurl.dylib "$OUT/libcurl.dylib"
strip -x "$OUT/libcurl.dylib"
codesign --force --sign - "$OUT/libcurl.dylib"
cp "$WORK/curl-8.23.0/COPYING" "$OUT/licenses/curl-COPYING.txt"
cp "$WORK/openssl-3.5.10/LICENSE.txt" "$OUT/licenses/openssl-LICENSE.txt"
cp "$WORK/libssh2-1.11.1/COPYING" "$OUT/licenses/libssh2-COPYING.txt"
cp "$WORK/nghttp2-1.71.0/COPYING" "$OUT/licenses/nghttp2-COPYING.txt"

ls -la "$OUT/libcurl.dylib"
echo "depends on:"
otool -L "$OUT/libcurl.dylib" | tail -n +2
