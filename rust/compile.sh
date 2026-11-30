# Builds the Rust implementation of envprocessor for the machine it is executed on.
#
#   /bin/bash rust/compile.sh          (from any directory)
#   xx "rust compile"                  (the same through the xx menu)
#
# Result:
#   rust/bin/<arch>/envprocessor       (arch: arm64 or x64), version inside is "dev"
#
# stdout: only the absolute path of the binary, so it can be consumed by other scripts:
#           BIN="$(/bin/bash rust/compile.sh)"
# stderr: everything else (progress, errors)
#
# Needs cargo (https://rustup.rs). Binaries of a release are not built with this script but by
# .github/workflows/tests.yml, for all platforms.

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

source "${_DIR}/bash/detect_arch.sh"

GREEN=$'\033[32m'
RESET=$'\033[0m'

BIN_PATH="${_DIR}/bin/${ARCH_DIR}/envprocessor"

echo "Building for target '${TARGET}' (arch: ${ARCH_DIR})..." >&2

# a local build never pretends to be a release
export ENVPROCESSOR_VERSION="dev"

if [[ -n "${TARGET}" ]]; then
  cargo build --release --target "${TARGET}" --manifest-path "${_DIR}/Cargo.toml" >&2
  BUILD_STATUS="${?}"
else
  cargo build --release --manifest-path "${_DIR}/Cargo.toml" >&2
  BUILD_STATUS="${?}"
fi

if [[ "${BUILD_STATUS}" -ne 0 ]]; then
  echo "${0} error: cargo build failed with exit code >${BUILD_STATUS}<" >&2
  exit "${BUILD_STATUS}"
fi

SRC_BIN="${_DIR}/target/${TARGET}/release/envprocessor"
if [[ ! -f "${SRC_BIN}" ]]; then
  SRC_BIN="${_DIR}/target/release/envprocessor"
fi

if [[ ! -f "${SRC_BIN}" ]]; then
  echo "${0} error: built binary not found at >${SRC_BIN}<" >&2
  exit 1
fi

mkdir -p "${_DIR}/bin/${ARCH_DIR}"

# A new file, not the old one overwritten in place: macOS kills (exit code 137) a binary whose
# file was overwritten while a process started from it was still running
rm -f "${BIN_PATH}"
cp "${SRC_BIN}" "${BIN_PATH}"

echo "${GREEN}Done. Binary:${RESET}" >&2

echo "${BIN_PATH}"
