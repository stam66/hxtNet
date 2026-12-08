# Certificate authorities

`cacert.pem` is Mozilla's list of trusted certificate authorities in PEM
format, as packaged by Homebrew (`ca-certificates` 2026-09-25, the file
`share/ca-certificates/cacert.pem`; not `etc/ca-certificates/cert.pem`, which
also has the certificates from that Mac's keychain). It goes into the
extension's `resources` folder and is used on Windows, where the shipped
libcurl has no list of its own and Windows only keeps the root certificates
it has already needed.

The same list is published at https://curl.se/docs/caextract.html. Replace
the file with a newer one from time to time: authorities are added and
removed a few times a year.
