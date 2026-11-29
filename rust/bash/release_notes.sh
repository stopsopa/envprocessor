# Body of the GitHub Release page of the Rust implementation (markdown), printed on stdout.
#
#   /bin/bash rust/bash/release_notes.sh <tag> <owner/repository> <directory with release files>
#
# example (from the root of the project):
#   /bin/bash rust/bash/release_notes.sh rust-v0.1.0 stopsopa/envprocessor release-dist > release_notes.md
#
# The directory has to contain SHA256SUMS.txt (lines "<hash>  <file>", what "shasum -a 256" prints)
# covering every binary of the release (envprocessor-*).
#
# The body consists of:
#   1. section "## <tag>" of rust/changelog.md (skipped when there is no such section)
#   2. for each binary a block of commands: download + verify its sha256 checksum.
#      The file lands in a new temporary directory (the block starts with cd to it) as
#      "envprocessor", README_RUST.md (Install -> 2. Install) continues from there
#   3. Dockerfile lines with the checksum, for the static (musl) binaries
#   4. table of checksums of all files
#
# Used by .github/workflows/rust.yml (job release). To see the result before a release:
#   xx "rust release notes preview" [tag]

_SHELL="$(ps -p $$ -o comm=)"; # bash || sh || zsh
_SHELL="$(basename ${_SHELL//-/})"
case ${_SHELL} in
  zsh)
    _DIR="$( cd "$( dirname "${(%):-%x}" )" && pwd -P )"
    ;;
  sh)
    # be carefull this will not work when sourcing this file in sh shell
    # will though work when called /bin/sh my_script.sh from any shell
    _DIR="$( cd "$( dirname "${0}" )" && pwd -P )"
    ;;
  *)
    _DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd -P )"
    ;;
esac

# rust/ directory
_RUST="$(cd "${_DIR}/.." && pwd)"

TAG="${1}"
REPOSITORY="${2}"
DIST="${3}"

if [[ -z "${TAG}" || -z "${REPOSITORY}" || -z "${DIST}" ]]; then
  echo "${0} error: usage: /bin/bash rust/bash/release_notes.sh <tag> <owner/repository> <directory> - got TAG=>${TAG}< REPOSITORY=>${REPOSITORY}< DIST=>${DIST}<" >&2
  exit 1
fi

SUMS="${DIST}/SHA256SUMS.txt"

if [[ ! -f "${SUMS}" ]]; then
  echo "${0} error: file >${SUMS}< doesn't exist" >&2
  exit 1
fi

BASE="https://github.com/${REPOSITORY}/releases/download/${TAG}"
README="https://github.com/${REPOSITORY}/blob/main/README_RUST.md"

# 1. everything between "## <tag>" and the next "## " heading
CHANGES=""
if [[ -f "${_RUST}/changelog.md" ]]; then
  CHANGES="$(awk -v tag="${TAG}" '
    /^## / { found = ($2 == tag); next }
    found { print }
  ' "${_RUST}/changelog.md")"
fi

if [[ -n "${CHANGES//[[:space:]]/}" ]]; then
  cat <<EEE
${CHANGES}

EEE
fi

cat <<EEE
### Installation & Checksum Verification

This is a release of the **Rust implementation** of envprocessor: one binary, no node needed. (The npm package has its own releases, tags \`vX.Y.Z\`.)

Pick the block of your platform. It creates a new temporary directory, downloads the binary there as \`envprocessor\` and verifies its checksum. Stay in that directory (the same terminal) for the next step.
Then go back to [README_RUST.md → Install → 2. Install](${README}#2-install) to move it to its place.

For a Docker image see [Dockerfile](#dockerfile) below.

EEE

# 2. one block of commands for one binary
function block {
  local FILE="${1}"
  local HASH="${2}"
  local PLATFORM="${FILE}"

  case "${FILE}" in
    envprocessor-darwin-arm64) PLATFORM="macOS, Apple Silicon" ;;
    envprocessor-linux-x64) PLATFORM="Linux, x64 (glibc: Debian, Ubuntu...)" ;;
    envprocessor-linux-arm64) PLATFORM="Linux, arm64 (glibc: Debian, Ubuntu...)" ;;
    envprocessor-linux-x64-musl) PLATFORM="Linux, x64, static (Alpine and any other distribution)" ;;
    envprocessor-linux-arm64-musl) PLATFORM="Linux, arm64, static (Alpine and any other distribution)" ;;
  esac

  cat <<EEE
#### ${PLATFORM}: \`${FILE}\`

\`\`\`bash
# New empty directory: the file is called envprocessor, downloading it
# to a directory which already has a file with this name would overwrite it
cd "\$(mktemp -d)"

# Download via curl:
curl -fL -o envprocessor \\
  ${BASE}/${FILE}

# Or download via wget:
wget -O envprocessor \\
  ${BASE}/${FILE}

# Verify checksum:
printf '%s\n' \\
  '${HASH}  envprocessor' \\
  | shasum -a 256 -c -
# (on Linux without shasum replace "shasum -a 256 -c -" with "sha256sum -c -")
# expected output:
#   envprocessor: OK
\`\`\`

EEE
}

while read -r HASH FILE; do
  if [[ -n "${FILE}" ]]; then
    block "${FILE}" "${HASH}"
  fi
done < "${SUMS}"

# 3. Dockerfile, only when the release has the static binaries
MUSL_X64="$(awk '$2 == "envprocessor-linux-x64-musl" { print $1 }' "${SUMS}")"
MUSL_ARM64="$(awk '$2 == "envprocessor-linux-arm64-musl" { print $1 }' "${SUMS}")"

if [[ -n "${MUSL_X64}" && -n "${MUSL_ARM64}" ]]; then
  cat <<EEE
### Dockerfile

The static binaries work in every Linux image (Alpine, Debian, distroless...). Docker downloads the file and refuses to build when the checksum doesn't match, nothing has to be installed in the image for that. Use the line of the architecture of your image:

\`\`\`dockerfile
# x64 (amd64)
ADD --checksum=sha256:${MUSL_X64} --chmod=755 \\
  ${BASE}/envprocessor-linux-x64-musl \\
  /usr/local/bin/envprocessor

# arm64
ADD --checksum=sha256:${MUSL_ARM64} --chmod=755 \\
  ${BASE}/envprocessor-linux-arm64-musl \\
  /usr/local/bin/envprocessor
\`\`\`

How to use it in the entrypoint: [README_RUST.md → Docker](${README}#docker).

EEE
fi

# 4. table of checksums
cat <<EEE
### SHA-256 Checksums

Also attached to this release as \`SHA256SUMS.txt\`.

| File | SHA-256 Checksum |
| --- | --- |
EEE

while read -r HASH FILE; do
  if [[ -n "${FILE}" ]]; then
    echo "| \`${FILE}\` | \`${HASH}\` |"
  fi
done < "${SUMS}"
