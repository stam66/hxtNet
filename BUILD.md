# Building and testing hxtNet

The [README](README.md) says what the library does and how to use it. This
file is for building it from source, and says how it is packaged and how
it works.

## Building the library

```
HXT=/path/to/HyperXTalk ./build.sh
```

`build.sh` compiles `src/net.lcb` with that checkout's `lc-compile` into
`build/com.hyperxtalk.library.net` and a `.lce`, and copies in the libcurl
for each platform from `third_party`.

## Built on GitHub

`.github/workflows/build.yml` runs on every push, so that nothing in a
release has to be built by hand:

- the libcurl for macOS is built from source by
  `tools/build-mac-libcurl.sh`, and the two Linux stubs with gcc;
- the libcurl for Windows is compared, byte for byte, with the curl
  project's download named in `third_party/win-x64/README.md`;
- the module is compiled with the `lc-compile` of the released HyperXTalk;
- the library, tsNet and SFTP/FTPS checks are run in the released
  HyperXTalk engine on macOS, Linux and Windows (the SFTP/FTPS step uses a
  public server, so its failure does not stop a build).

Each run keeps the `.lce` and the test kit it built as artifacts, and its
log gives the SHA-256 of the libcurl it built. Pushing a tag like `v0.3.5`
also drafts a release with those files and `tsnet.hyperxtalkscript`; write
its notes and publish it on GitHub.

A build on another machine does not give the same bytes as the workflow's
(the compiler and the date differ), but the same script gives a library with
the same functions and the same dependencies.

## Running the tests

```
./test/run.sh
./test/run.sh tsnet
./test/run.sh sftp
test/sshd/run.sh && ./test/run.sh sshkeys
```

- `./test/run.sh` starts local HTTP, FTP and mail servers
  (`test/server.py`, needs python3) and runs about 135 checks in a
  headless engine.
- `./test/run.sh tsnet` runs the 72 checks of the tsNet layer.
- `./test/run.sh sftp` runs about 30 checks of SFTP and FTPS against a
  public test server, which needs the internet.
- `./test/run.sh sshkeys` runs 34 checks of SFTP with key files and of
  SCP. `test/sshd/run.sh` first starts a throwaway SSH server in Docker on
  port 2222 and makes the keys in `build/test/sshkeys`
  (`test/sshd/run.sh stop` removes the server). On another machine, copy
  that folder of keys over and set `HXTNET_SSH` to the server's address,
  for example `10.0.0.5:2222`.

On Windows, with the built `build` folder copied over and python installed:

```
powershell -ExecutionPolicy Bypass -File test\run.ps1 -Engine "C:\path\to\HyperXTalk.exe"
powershell -ExecutionPolicy Bypass -File test\run.ps1 -Engine "C:\path\to\HyperXTalk.exe" -Script tsnet
powershell -ExecutionPolicy Bypass -File test\run.ps1 -Engine "C:\path\to\HyperXTalk.exe" -Script sftp
```

To run the checks on Linux from a Mac (needs Docker and the `hxtweb-engine`
image, which holds the Linux engine):

```
docker build --platform linux/amd64 -t hxtnet-test -f test/Dockerfile.linux test
docker run --rm --platform linux/amd64 -v "$PWD":/work -e HXT_ENGINE=/opt/hxt/engine -e LANG=C.UTF-8 -e LC_ALL=C.UTF-8 --entrypoint bash hxtnet-test -c 'cd /work && ./test/run.sh'
```

## The test stack and the test kit

`demo/hxtNetTest.hyperxtalk` is built from `demo/hxtNetTest-stackscript.txt`
by `./test/run.sh build_demo`; `./test/run.sh demo` opens it off screen and
presses its buttons.

```
./build.sh && ./tools/make-kit.sh
```

makes `build/hxtNet-test-kit` (and a `.zip`): the stack, the built library,
the tsNet script and a README, to copy to any Mac, Windows or Linux
machine.

## How it is packaged

```
com.hyperxtalk.library.net.lce
  manifest.xml
  module.lcm                      the same file on every platform
  code/arm64-mac/libcurl.dylib    a real libcurl, 5.3 MB
  code/x86_64-linux/libcurl.so    a stub: see below
  code/arm64-linux/libcurl.so     the same stub for ARM
  code/x86_64-win32/libcurl.dll   a real libcurl, 3.7 MB
```

The bindings name the library `libcurl`. The engine loads it from the
extension's `code` folder for the platform it is running on, and from the
system where there is none.

- **macOS:** `third_party/mac-arm64/libcurl.dylib` is curl 8.23.0 with
  OpenSSL, libssh2 and nghttp2 linked into it, built from their source
  releases for macOS 12 and Apple Silicon.
  It depends only on macOS itself and checks certificates against the
  Mac's own trust settings. curl carries one fix of ours, for FTPS (see
  "FTPS and TLS versions" in the README). Without the file the system's libcurl is used,
  which has no SFTP. An app that carries it must sign it with the app's
  own identity.

- **Linux:** systems have libcurl as `libcurl.so.4`, a name the engine does
  not look for. `code/x86_64-linux/libcurl.so` (and `code/arm64-linux`) is a small library with no
  code in it, only a dependency on `libcurl.so.4`, so loading it brings in
  the system's libcurl. A system
  that has only the GnuTLS build (`libcurl-gnutls.so.4`) needs the
  `libcurl4` package.
- **Windows:** has `curl.exe` but no `libcurl.dll`, so one is shipped:
  `third_party/win-x64/libcurl.dll`, from the curl project's official
  Windows build (see the README beside it for the source and checksum). It
  needs only Windows' own DLLs. It has no list of certificate authorities,
  and Windows keeps only the root certificates it has already needed, so the
  extension carries Mozilla's list (`resources/cacert.pem`, from
  `third_party/ca`). The library reads it and hands it to libcurl from
  memory, together with what Windows has. Replace the file with a newer one
  from time to time.

## How it works

- libcurl's multi interface runs the transfers. A script-only stack the
  library creates (`revHXTNetTicker`) sends itself a message every 10
  milliseconds while any request is active, and each time the library moves
  the transfers along and posts the callbacks of those that have finished.
- `curl_easy_setopt` is variadic; LCB can call it, but each extra argument
  must be a variable of a C type.
- libcurl hands over the response through two LCB handlers passed to it as
  C callbacks.

## Rebuilding the libcurl for each platform

These are in `third_party` already; they only need rebuilding to move to a
newer curl.

- **macOS:** `./tools/build-mac-libcurl.sh` builds
  `third_party/mac-arm64/libcurl.dylib` from the source releases of curl,
  OpenSSL, libssh2 and nghttp2. It downloads them into `build/mac-libcurl`
  (about 60 MB), checks each against its SHA-256, and takes 5 to 10
  minutes. It needs Xcode's command line tools and perl. It applies
  `tools/curl-sectrust-session.patch`, which can go once a curl release
  fixes [curl issue 24345](https://github.com/curl/curl/issues/24345).
- **Linux:** `./tools/build-linux-stub.sh` builds the small stub libraries
  `third_party/linux-x64/libcurl.so` and `third_party/linux-arm64/libcurl.so`
  that bring in the system's `libcurl.so.4`. It needs Docker.
- **Windows:** `third_party/win-x64/libcurl.dll` is the curl project's own
  build; the README beside it has the source and checksum.
- **Certificates for Windows:** `third_party/ca` holds Mozilla's list;
  replace it with a newer one from time to time.
