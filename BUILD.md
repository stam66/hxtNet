# Building and testing hxtNet

The [README](README.md) says what the library does and how to use it. This
file is for building it from source.

## Building the library

```
HXT=/path/to/HyperXTalk ./build.sh
```

`build.sh` compiles `src/net.lcb` with that checkout's `lc-compile` into
`build/com.hyperxtalk.library.net` and a `.lce`, and copies in the libcurl
for each platform from `third_party`.

## Running the tests

```
./test/run.sh
./test/run.sh tsnet
./test/run.sh sftp
```

- `./test/run.sh` starts local HTTP, FTP and mail servers
  (`test/server.py`, needs python3) and runs about 135 checks in a
  headless engine.
- `./test/run.sh tsnet` runs the 72 checks of the tsNet layer.
- `./test/run.sh sftp` runs about 30 checks of SFTP and FTPS against a
  public test server, which needs the internet.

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

## The libcurl for each platform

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
