# Detects the platform this script is executed on. It defines nothing else, no output.
# Designed to be sourced:
#
#   source "${_DIR}/bash/detect_arch.sh"
#
# After that:
#   ARCH_DIR   arm64 | x64 | (output of uname -m for anything else)   -> rust/bin/<ARCH_DIR>/envprocessor
#   TARGET     target triple for cargo build --target, empty when the platform is not on the list
#              (cargo builds for the host then)

OS="$(uname -s)"
ARCH="$(uname -m)"

case "${OS}" in
  Darwin)
    case "${ARCH}" in
      arm64|aarch64)
        ARCH_DIR="arm64"
        TARGET="aarch64-apple-darwin"
        ;;
      x86_64|amd64)
        ARCH_DIR="x64"
        TARGET="x86_64-apple-darwin"
        ;;
      *)
        ARCH_DIR="${ARCH}"
        TARGET=""
        ;;
    esac
    ;;
  Linux)
    case "${ARCH}" in
      arm64|aarch64)
        ARCH_DIR="arm64"
        TARGET="aarch64-unknown-linux-gnu"
        ;;
      x86_64|amd64)
        ARCH_DIR="x64"
        TARGET="x86_64-unknown-linux-gnu"
        ;;
      *)
        ARCH_DIR="${ARCH}"
        TARGET=""
        ;;
    esac
    ;;
  *)
    ARCH_DIR="${ARCH}"
    TARGET=""
    ;;
esac
