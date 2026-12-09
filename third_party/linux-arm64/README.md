# libcurl stub for Linux (arm64)

`libcurl.so` has no curl in it. It is an empty shared library whose only
content is a dependency on the system's `libcurl.so.4`: the engine loads it
from the extension's code folder under the name the bindings use, which
brings in the system's libcurl.

It is built by the "Linux stub" job of `.github/workflows/build.yml` (and,
the same way, by `tools/build-linux-stub.sh` in Docker). The file here is
the `stub-linux-arm64` artifact of the workflow run
https://github.com/stam66/hxtNet/actions/runs/48358829941 (commit f2aca1a),
whose log gives its SHA-256:

    0a0e65b2b50b8d95f035b690e0b7b73b4eed16d9ae3cad708adc03fc20f7b571

The build gives the same bytes each time: the stub built in Docker on a Mac
before the workflow existed is identical to this one.
