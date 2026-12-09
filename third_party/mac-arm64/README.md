# libcurl for macOS (arm64)

`libcurl.dylib` is built by `tools/build-mac-libcurl.sh` from the projects'
own source releases, each checked against its SHA-256:

- curl 8.23.0
- OpenSSL 3.5.10 (TLS, and the cryptography of SSH)
- libssh2 1.11.1 (SFTP and SCP)
- nghttp2 1.71.0 (HTTP/2)

curl carries one change, `tools/curl-sectrust-session.patch`: with keychain
trust, curl 8.23.0 never reuses a TLS 1.2 session, which breaks FTPS with
servers that require the data connection to reuse the control connection's
session.

The three libraries are linked into it, so it depends on nothing but macOS
itself: 12.0 or later, Apple Silicon. It is signed ad hoc; an app that
carries it signs it again with the app's own identity.

It is shipped because the libcurl that comes with macOS has no SFTP. Their
licences are in `licenses/`.
