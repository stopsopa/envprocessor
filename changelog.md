# Release Notes

Each release has its own `## vX.Y.Z` section. The release workflow (`.github/workflows/tests.yml`, job `release`) copies the section matching the pushed tag to the top of the GitHub release page (`bash/release_notes.sh`), so add the section before running `tags.sh` (`xx publish`). To see the page before releasing: `xx "release notes preview" vX.Y.Z`.

One release covers both implementations with the same version: the npm package (TypeScript) and the binaries (Rust).

Older releases: `v1.11.2` and below are releases of the npm package only (their notes are on the [releases page](https://github.com/stopsopa/envprocessor/releases)), `rust-v0.0.1` was the only separate release of the binary.

## v1.12.0

- Variables in the generated file are ordered by name, no matter in what order they are defined in the environment (both implementations, also the report of `--verbose`). New exported function `sortByKey()` in `envprocessor/preprocessor`.
- The Rust implementation of the command line tool is released together with the npm package, under the same version: binaries for macOS arm64, Linux x64 and arm64 (glibc), Linux x64 and arm64 static (musl, for Alpine and any other image), with `SHA256SUMS.txt`. See [README_RUST.md](https://github.com/stopsopa/envprocessor/blob/main/README_RUST.md).
