# Release Notes of the Rust implementation

Each release of the binary has its own `## rust-vX.Y.Z` section. The release workflow (`.github/workflows/rust.yml`) copies the section matching the pushed tag to the top of the GitHub release page (`rust/bash/release_notes.sh`), so add the section before running `rust/tag.sh` (`xx "rust publish"`). To see the page before releasing: `xx "rust release notes preview" rust-vX.Y.Z`.

Tags of the binary are `rust-vX.Y.Z`. Tags `vX.Y.Z` belong to the npm package (created by semantic-release in `.github/workflows/tests.yml`), the two version lines are independent.

## rust-v0.1.0

First release of `envprocessor` as a single binary without dependencies, for places where there is no node (e.g. an nginx container serving a static frontend). A port of the command line tool of the npm package:

- The same options, the same mask and byte for byte the same generated file as `envprocessor` from npm.
- `--enrichCommand` / `--enrichCommandEnv` instead of `--enrichModule` / `--enrichModuleEnv`: a shell command which gets the picked variables as json on stdin and prints the final json object on stdout.
- `--verboseEnv`, `--help`, `--version`.
- Binaries: macOS arm64, Linux x64 and arm64 (glibc), Linux x64 and arm64 static (musl, for Alpine and any other image).

Documentation: [README_RUST.md](https://github.com/stopsopa/envprocessor/blob/main/README_RUST.md)
