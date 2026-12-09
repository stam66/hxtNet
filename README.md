# hxtNet

Non-blocking HTTP and HTTPS for HyperXTalk, with FTP, FTPS, SFTP and SMTP,
as an alternative to tsNet. A prototype: one LCB library,
`com.hyperxtalk.library.net`, that binds libcurl directly with no C code,
and a script library with tsNet's own handlers for scripts written for
tsNet.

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
| macOS (arm64) | a `libcurl.dylib` in the extension (curl 8.23.0, built by `tools/build-mac-libcurl.sh`) | all checks pass |
| Linux (x86_64) | the system's `libcurl.so.4`, through a stub in the extension | all checks pass in a Docker container |
| Linux (arm64) | the same, with an ARM stub | all checks pass (Ubuntu 26.04 VM, engine built from upstream PR 619) |
| Windows (x86_64) | a `libcurl.dll` in the extension (curl 8.23.0, the curl project's own build) | all checks pass (Windows 11, Debug engine); HTTPS works from the test stack |

The protocols depend on the libcurl in use:

| Platform | HTTP, HTTPS | FTP | FTPS | SFTP | SMTP |
|---|---|---|---|---|---|
| macOS | yes | yes | yes | yes | yes |
| Linux | yes | yes | yes | yes | yes |
| Windows | yes | yes | yes | yes | yes |

- **macOS:** the libcurl that comes with macOS has no SFTP, so the
  extension carries its own. Certificates are checked against the Mac's
  keychain, as before.
- **SFTP** trusts a server the first time it is met and holds it to its
  key after that, the same on every platform: see "Which SFTP servers are
  trusted" below.
- **FTPS** works with nothing set on every platform; on Windows it is held
  to TLS 1.2: see "FTPS and TLS versions" below.

SFTP and FTPS have been tried against one public test server, on all
three platforms. Tested headless, and from the test stack in the IDE; not
yet in a standalone.

## Handlers

Every parameter must be given; pass `empty` for the ones you do not need.

| Handler | Does |
|---|---|
| `hxtNetGet(pURL, pHeaders, pCallback)` | starts a GET |
| `hxtNetPost(pURL, pHeaders, pBody, pCallback)` | starts a POST |
| `hxtNetPut(pURL, pHeaders, pBody, pCallback)` | starts a PUT |
| `hxtNetDelete(pURL, pHeaders, pCallback)` | starts a DELETE |
| `hxtNetHead(pURL, pHeaders, pCallback)` | starts a HEAD, which asks for the headers alone |
| `hxtNetRequest(pMethod, pURL, pHeaders, pBody, pCallback)` | starts a request with any method (PATCH, ...) |
| `hxtNetSend(pRequestArray)` | starts a request described by an array, with settings of its own (below) |
| `hxtNetSendSync(pRequestArray)` | the same, blocking; returns the array `hxtNetRequestSync` does |
| `hxtNetRequestSync(pMethod, pURL, pHeaders, pBody)` | blocks, and returns an array: `status`, `headers`, `body`, `error` |
| `hxtNetCancel(pId)` | abandons a request; its callback is not sent |
| `hxtNetProgress(pId)` | body bytes received so far, or -1 if not active |
| `hxtNetConnections()` | the ids of the active requests, one per line |
| `hxtNetSetConnectTimeout pSeconds` | longest to reach the server; default 30, 0 is no limit |
| `hxtNetSetStallTimeout pSeconds` | longest with no data moving; default 30, 0 is no limit |
| `hxtNetSetTimeout pSeconds` | longest a whole request may take; 0 (default) is no limit |
| `hxtNetSetFollowRedirects pBoolean` | default true |
| `hxtNetSetProxy pProxy, pNoProxy, pUsername, pPassword` | a proxy for every request; all empty for none |
| `hxtNetSetVerifyCertificates pBoolean` | default true |
| `hxtNetSetCertificateFile pPath` | a PEM file of certificate authorities to trust; empty for the default |
| `hxtNetCertificateFile()` | the file in use, or empty for the system's own list |
| `hxtNetVersion()` | the libcurl in use |

The starting handlers return the connection id.

- `pHeaders` is text, one `Name: value` per line.
- `pBody` is text (sent as UTF-8) or binary data (sent as it is). It goes out
  as `application/x-www-form-urlencoded` unless `pHeaders` has a
  `Content-Type`.
- The callback gets `pId, pStatus, pHeaders, pBody, pError, pInfo`. `pBody` is
  binary data. `pError` is empty unless the transfer itself failed (no
  connection, timeout); a 404 is a status, not an error.
  `pInfo` is an array, empty unless the request asked for a file or for the
  headers it sent.
- At most 8 connections are open to one host at a time; further requests
  wait their turn.
- Compressed responses (gzip, deflate) are decoded.

## Building and testing

```
HXT=/path/to/HyperXTalk ./build.sh
./test/run.sh
```

`build.sh` compiles `src/net.lcb` with that checkout's `lc-compile` into
`build/com.hyperxtalk.library.net` and a `.lce`. `test/run.sh` starts local
HTTP, FTP and mail servers (`test/server.py`, needs python3) and runs about
135 checks in a headless engine. `./test/run.sh tsnet` runs the 72 checks of
the tsNet layer, and `./test/run.sh sftp` runs about 30 checks of SFTP and
FTPS against a public test server, which needs the internet.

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
  releases by `tools/build-mac-libcurl.sh` for macOS 12 and Apple Silicon.
  It depends only on macOS itself and checks certificates against the
  Mac's own trust settings. curl carries one fix of ours, for FTPS (see
  "FTPS and TLS versions"). Without the file the system's libcurl is used,
  which has no SFTP. An app that carries it must sign it with the app's
  own identity.

- **Linux:** systems have libcurl as `libcurl.so.4`, a name the engine does
  not look for. `code/x86_64-linux/libcurl.so` (and `code/arm64-linux`) is a small library with no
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

## A request as an array

`hxtNetSend` takes one array, so a request can have settings that apply to
it alone, write its answer to a file, and report its progress:

    put "https://example.com/big.zip" into tRequest["url"]
    put specialFolderPath("documents") & "/big.zip" into tRequest["file"]
    put "downloadProgress" into tRequest["progress"]
    put "downloadDone" into tRequest["callback"]
    put 120 into tRequest["stallTimeout"]
    get hxtNetSend(tRequest)

    on downloadProgress pId, pBytesReceived, pBytesExpected, pBytesSent, pBytesToSend
       -- about ten times a second while something changes; -1 is "not known"
    end downloadProgress

    on downloadDone pId, pStatus, pHeaders, pBody, pError, pInfo
       -- pInfo["file"] is the path if the file was written
    end downloadDone

| Key | Meaning |
|---|---|
| `url` | needed; everything else is optional |
| `method` | default GET, or POST when there is a body |
| `headers`, `body`, `callback` | as for `hxtNetRequest` |
| `uploadFile` | path of a file to send as the body (read into memory first) |
| `file` | path to write the response body to, as it arrives |
| `progress` | message to send as the transfer goes on |
| `sentHeaders` | true to get the headers that were sent, in `pInfo["sentHeaders"]` |
| `timeout`, `connectTimeout`, `stallTimeout` | seconds, for this request |
| `followRedirects`, `verifyCertificates` | true or false, for this request |
| `certificateFile` | certificate authorities for this request |
| `proxy`, `noProxy`, `proxyUsername`, `proxyPassword` | a proxy for this request |
| `username`, `password` | for a server that asks for them |
| `range`, `resumeFrom` | part of a download; `resumeFrom` with `file` adds to the file that is there |
| `cookies`, `cookieFile`, `cookieJar` | cookies to send, a file to read them from, a file to write them to |
| `userAgent`, `referer`, `failOnHTTPError` | |

With `file`, the callback's `pBody` is empty. If the server answers with an
error status the file is not touched and `pBody` has the server's answer; if
the transfer fails part way, or is cancelled, the part file is removed.

## FTP, FTPS and SFTP

The same handlers take a URL starting `ftp://`, `ftps://` or `sftp://`,
with the name and password in the URL or as `username` and `password`.

    -- download
    get hxtNetGet("ftp://user:pass@ftp.example.com/folder/file.dat", empty, "gotFile")

    -- upload, making the folders that are missing
    put "sftp://sftp.example.com/home/me/new/file.dat" into tRequest["url"]
    put "me" into tRequest["username"]
    put "secret" into tRequest["password"]
    put specialFolderPath("documents") & "/file.dat" into tRequest["uploadFile"]
    put true into tRequest["createDirs"]
    put "sent" into tRequest["callback"]
    get hxtNetSend(tRequest)

A body or `uploadFile` is uploaded to the URL. Otherwise the URL is
downloaded, and a URL that ends in `/` gives a listing of the folder. The
callback's `pStatus` is the server's last reply code (226 after an FTP
transfer) and `pHeaders` its replies. If the transfer fails, `pError` says
why and `pInfo["curlCode"]` is libcurl's number for it.

| Key | Meaning |
|---|---|
| `createDirs` | true to make the folders of an upload that are missing |
| `listNames` | true for a listing of names alone |
| `commands`, `commandsAfter` | commands for the server, one per line, before and after the transfer |
| `noTransfer` | true to carry out the commands and transfer nothing |
| `useTLS` | `all` to insist on encryption on an `ftp://` URL, or `control`, or `try` |
| `tlsMin`, `tlsMax` | `1.2` or `1.3`: the oldest and newest TLS to use, for any encrypted connection |
| `activePort`, `ascii` | active FTP; transfer as text |
| `privateKeyFile`, `publicKeyFile`, `keyPassphrase` | a key for SFTP |
| `hostKeyCheck`, `knownHostsFile`, `hostKeySHA256`, `hostKeyMD5` | which SFTP servers to trust (below) |

A connection to an FTP server is kept and used again, and the server
remembers the folder it was left in, so give full paths in `commands`.

### Which SFTP servers are trusted

The rule is the same on macOS, Windows and Linux, and is the one `ssh`
follows: a server is trusted the first time it is met, and its key is
recorded in a known hosts file. From then on, a server at that address
that shows another key is refused (`pInfo["curlCode"]` is 60), because it
may be someone standing in for the real one.

| Key | Meaning |
|---|---|
| `hostKeyCheck` | `firstUse` (the default); `strict` to refuse any server not in the file already; `off` to connect to any server |
| `knownHostsFile` | the known hosts file; the default is `.hxtnet/known_hosts` in the home folder |
| `hostKeySHA256`, `hostKeyMD5` | a fingerprint of the server's key, as `ssh` prints it (`SHA256:...`, or 32 hexadecimal digits with or without colons); only a server with that key is accepted and the file is not looked at |

- The file is the library's own, not `ssh`'s `~/.ssh/known_hosts`; name
  that one in `knownHostsFile` to use it.
- When a server's key really has changed, remove its line from the file.
  The error says which file, and gives the fingerprints of the key the
  server showed.
- `firstUse` cannot tell an impostor from the real server on the first
  connection. Where that matters, use `strict` with a file made
  beforehand (`ssh-keyscan host`), or a fingerprint.
- The library works fingerprints out itself, so they do not depend on what
  the libcurl in use can do (the one shipped for Windows cannot do MD5).
- A server has several keys and which one it shows depends on the
  platform (one test server showed macOS and Windows its ECDSA key and
  Linux its Ed25519 key), so a fingerprint that works on one may be
  refused on another; the error gives the one that was shown.

The tsNet layer follows the same rule, which is stricter than tsNet
itself: tsNet connects to any server unless the `ssh_host_public_key`
setting gives a fingerprint. `tsNetVerifySSHHostKey false` brings that
back for all transfers, and the settings `host_key_check`,
`known_hosts_file` and `host_key_sha256` do for one transfer what the
keys above do. None of these is part of tsNet.

### FTPS and TLS versions

Many FTP servers send a file only over a data connection that reuses the
TLS session of the control connection, and cut the transfer short
otherwise ("transfer closed with ... bytes remaining to read"). Two of
the libcurl builds needed help with that:

- **Windows:** the libcurl is built on LibreSSL, which cannot reuse a TLS
  1.3 session, so the library holds FTP and FTPS to TLS 1.2 unless the
  request sets `tlsMin` or `tlsMax` itself. TLS 1.2 is still a sound
  protocol; nothing else is affected. Asking for TLS 1.3 with `tlsMin`
  brings the problem back.
- **macOS:** curl 8.23.0, when it checks certificates against the
  keychain, never reuses a TLS 1.2 session. The libcurl in the extension
  is built with a fix (`tools/curl-sectrust-session.patch`), reported to
  the curl project as [issue 24345](https://github.com/curl/curl/issues/24345);
  the patch can go once a curl release has one.
- **Linux:** the system's libcurl is not affected.

## Mail

    put "smtp://smtp.example.com:587" into tRequest["url"]
    put "all" into tRequest["useTLS"]
    put "me@example.com" into tRequest["username"]
    put "secret" into tRequest["password"]
    put "me@example.com" into tRequest["mailFrom"]
    put "you@example.com" & return & "other@example.com" into tRequest["mailTo"]
    put tMessage into tRequest["body"]
    put "mailSent" into tRequest["callback"]
    get hxtNetSend(tRequest)

The body is the whole message, headers and all, with lines ending CRLF.
`smtps://` is encrypted from the start; `useTLS` on `smtp://` is STARTTLS.

## Scripts written for tsNet

`src/tsnet.hyperxtalkscript` is a script library with tsNet's handlers,
carried out by this library. With the Net library loaded:

    start using stack "/path/to/tsnet.hyperxtalkscript"

and a script written for tsNet runs as it is:

    put tsNetGet("1", "https://example.com/", tHeaders, "transferComplete") into tResult

    on transferComplete pID, pResult, pBytes, pCurlCode
       put tsNetRetrData(pID, tError) into tData
       tsNetCloseConn pID
    end transferComplete

- **Covered:** all the transfer handlers, calling back and waiting
  (`tsNetGet`, `tsNetGetFile`, `tsNetHead`, `tsNetPost`, `tsNetUpload`,
  `tsNetUploadFile`, `tsNetCustom`, `tsNetCustomUpload`,
  `tsNetCustomUploadFile`, `tsNetSendCmd`, `tsNetSmtp`, `tsNetSmtpFile` and
  their `Sync` forms); `tsNetRetrData`, `tsNetRetrHeaders`,
  `tsNetRetrSentHeaders`, `tsNetRetrError`, `tsNetGetStatus`,
  `tsNetCloseConn`; `tsNetSetStatusCallback`; the settings array; and
  `tsNetSetTimeouts`, `tsNetSetProxy`, `tsNetCABundle`,
  `tsNetVerifySSLPeer`, `tsNetRedirEnable`, `tsNetCreateMissingDirs`,
  `tsNetSetFTPPort`, `tsNetSetDirNLST`.
- **Accepted, but do nothing:** `tsNetSetDebugCallback`,
  `tsNetGenerateKey`, `tsNetSSLNoRevoke`, `tsNetLibUrlReuseConnection`, and
  the settings `max_recv_speed`, `max_send_speed`, `proxy_http_10` and
  `trace`.
- **Different:** an SFTP server whose key has changed since it was first
  met is refused (see "Which SFTP servers are trusted"). The `Sync`
  handlers block, and no messages are handled while they wait. `tsNetVersion()` names hxtNet and its libcurl. Error
  texts start `tsneterr: (N)` with libcurl's number, but the words after it
  are libcurl's own.

## What is left

Not yet tried:

- A standalone, on each platform. On macOS that means a signed, notarised
  app, which must sign the libcurl it carries; on Windows, confirming the
  certificate list goes with it.
- Windows on a network with its own root certificate in the Windows store.
- SFTP with key files (`privateKeyFile` and the rest), and SCP; SFTP has
  only been tried with a password, against one public test server.

Not yet built:

- Uploading a file without reading it into memory first.
- Limits on transfer speed, and the debug callback of tsNet.
- A libcurl for Intel Macs; the one shipped is for Apple Silicon only.
- An ARM build of Windows would need its own `code` folder.

## Licence

hxtNet is under the MIT licence: see `LICENSE`. The libcurl shipped for
Windows and the libraries built into it have their own licences, in
`third_party/win-x64/licenses`, as do those built into the one for macOS,
in `third_party/mac-arm64/licenses`, and the certificate list in
`third_party/ca` is Mozilla's (see the README beside it).
