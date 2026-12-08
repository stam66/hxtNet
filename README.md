# hxtNet

Non-blocking HTTP and HTTPS for HyperXTalk, as an alternative to tsNet. A
prototype: one LCB library, `com.hyperxtalk.library.net`, that binds libcurl
directly with no C code.

A request returns at once with a connection id. When it finishes, a callback
message is sent to the object whose script made the request. Any number of
requests can run at the same time while your scripts and the interface carry
on.

```
on mouseUp
   get hxtNetGet("https://example.com/", empty, "pageLoaded")
end mouseUp

on pageLoaded pId, pStatus, pHeaders, pBody, pError
   if pError is not empty then
      answer pError
   else
      put textDecode(pBody, "utf8") into field "Page"
   end if
end pageLoaded
```

## Status

One extension file, `com.hyperxtalk.library.net.lce`, for every platform.
The compiled module is the same everywhere and uses only libcurl and
functions of the engine itself, nothing from a C runtime.

| Platform | libcurl comes from | State |
|---|---|---|
| macOS (arm64) | the system | all checks pass |
| Linux (x86_64) | the system's `libcurl.so.4`, through a stub in the extension | all checks pass in a Docker container |
| Windows (x86_64) | a `libcurl.dll` in the extension (curl 8.23.0, the curl project's own build) | all checks pass (Windows 11, Debug engine); HTTPS works from the test stack |

Tested headless only, not yet in a stack in the IDE or in a standalone.

## Handlers

Every parameter must be given; pass `empty` for the ones you do not need.

| Handler | Does |
|---|---|
| `hxtNetGet(pURL, pHeaders, pCallback)` | starts a GET |
| `hxtNetPost(pURL, pHeaders, pBody, pCallback)` | starts a POST |
| `hxtNetPut(pURL, pHeaders, pBody, pCallback)` | starts a PUT |
| `hxtNetDelete(pURL, pHeaders, pCallback)` | starts a DELETE |
| `hxtNetRequest(pMethod, pURL, pHeaders, pBody, pCallback)` | starts a request with any method (PATCH, HEAD, ...) |
| `hxtNetRequestSync(pMethod, pURL, pHeaders, pBody)` | blocks, and returns an array: `status`, `headers`, `body`, `error` |
| `hxtNetCancel(pId)` | abandons a request; its callback is not sent |
| `hxtNetProgress(pId)` | body bytes received so far, or -1 if not active |
| `hxtNetConnections()` | the ids of the active requests, one per line |
| `hxtNetSetConnectTimeout pSeconds` | longest to reach the server; default 30, 0 is no limit |
| `hxtNetSetStallTimeout pSeconds` | longest with no data moving; default 30, 0 is no limit |
| `hxtNetSetTimeout pSeconds` | longest a whole request may take; 0 (default) is no limit |
| `hxtNetSetFollowRedirects pBoolean` | default true |
| `hxtNetSetVerifyCertificates pBoolean` | default true |
| `hxtNetSetCertificateFile pPath` | a PEM file of certificate authorities to trust; empty for the default |
| `hxtNetCertificateFile()` | the file in use, or empty for the system's own list |
| `hxtNetVersion()` | the libcurl in use |

The starting handlers return the connection id.

- `pHeaders` is text, one `Name: value` per line.
- `pBody` is text (sent as UTF-8) or binary data (sent as it is). It goes out
  as `application/x-www-form-urlencoded` unless `pHeaders` has a
  `Content-Type`.
- The callback gets `pId, pStatus, pHeaders, pBody, pError`. `pBody` is
  binary data. `pError` is empty unless the transfer itself failed (no
  connection, timeout); a 404 is a status, not an error.
- At most 8 connections are open to one host at a time; further requests
  wait their turn.
- Compressed responses (gzip, deflate) are decoded.

## Building and testing

```
HXT=/path/to/HyperXTalk ./build.sh
./test/run.sh
```

`build.sh` compiles `src/net.lcb` with that checkout's `lc-compile` into
`build/com.hyperxtalk.library.net` and a `.lce`. `test/run.sh` starts a local
HTTP server (`test/server.py`, needs python3) and runs about 70 checks in a
headless engine.

On Windows, with the built `build` folder copied over and python installed:

```
powershell -ExecutionPolicy Bypass -File test\run.ps1 -Engine "C:\path\to\HyperXTalk.exe"
```

To run the checks on Linux from a Mac (needs Docker and the `hxtweb-engine`
image, which holds the Linux engine):

```
docker build --platform linux/amd64 -t hxtnet-test -f test/Dockerfile.linux test
docker run --rm --platform linux/amd64 -v "$PWD":/work -e HXT_ENGINE=/opt/hxt/engine --entrypoint bash hxtnet-test -c 'cd /work && ./test/run.sh'
```

## Trying it by hand

`demo/hxtNetTest.hyperxtalk` is a window for making requests: method, URL,
headers and body, with the response and a log. **Quick check** makes seven
requests whose outcome is known (an HTTPS page, a refused connection, five
at once) and says PASS or FAIL, so one click tells whether the library
works on a machine. It needs the internet.

The stack loads the library from `../build`, or from a folder
`com.hyperxtalk.library.net` beside it. To take it to another machine:

```
./build.sh && ./tools/make-kit.sh
```

makes `build/hxtNet-test-kit` (and a `.zip`): the stack, the built library
and a README. Copy the folder to a Mac, Windows or Linux machine and open
the stack in HyperXTalk.

The stack is built from `demo/hxtNetTest-stackscript.txt` by
`./test/run.sh build_demo`; `./test/run.sh demo` opens it off screen and
presses its buttons.

## How it is packaged

```
com.hyperxtalk.library.net.lce
  manifest.xml
  module.lcm                      the same file on every platform
  code/x86_64-linux/libcurl.so    a stub: see below
  code/x86_64-win32/libcurl.dll   a real libcurl, 3.7 MB
```

The bindings name the library `libcurl`. The engine loads it from the
extension's `code` folder for the platform it is running on, and from the
system where there is none, which is the case on macOS.

- **Linux:** systems have libcurl as `libcurl.so.4`, a name the engine does
  not look for. `code/x86_64-linux/libcurl.so` is a 15 KB library with no
  code in it, only a dependency on `libcurl.so.4`, so loading it brings in
  the system's libcurl. `tools/build-linux-stub.sh` builds it. A system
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

## What is left

- **Windows:** a standalone, to confirm the certificate list goes with it; a
  network with its own root certificate in the Windows store.
- Download straight to a file, upload from a file, and upload progress.
- A message when a request makes progress, instead of asking with
  `hxtNetProgress`.
- Per-request settings (the settings now apply to every request started
  afterwards), authentication helpers, proxies, cookies.
- Trying it in the IDE and in a standalone, on each platform.
- ARM builds of Linux and Windows would each need their own `code` folder.
