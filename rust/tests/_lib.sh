# Common part of every rust/tests/test*/test.sh, sourced as their first step:
#
#   source "${_DIR}/../_lib.sh"
#
# What a test gets:
#   BIN      absolute path of the compiled binary (rust/bin/<arch>/envprocessor, from rust/compile.sh)
#   _ROOT    root of the repository
#   pwd      a new empty temporary directory, removed when the test ends
#   fail     function: prints the message as an error and exits with 1
#   same     function: same "<what is compared>" "<expected>" "<actual>", fails when they differ
#
# A test passes when it exits with 0. Run one alone: /bin/bash rust/tests/test001/test.sh

_SHELL="$(ps -p $$ -o comm=)"; # bash || sh || zsh
_SHELL="$(basename ${_SHELL//-/})"
case ${_SHELL} in
  zsh)
    _LIB_DIR="$( cd "$( dirname "${(%):-%x}" )" && pwd -P )"
    ;;
  *)
    _LIB_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd -P )"
    ;;
esac

_RUST="$(cd "${_LIB_DIR}/.." && pwd)"
_ROOT="$(cd "${_LIB_DIR}/../.." && pwd)"

source "${_RUST}/bash/detect_arch.sh"

BIN="${_RUST}/bin/${ARCH_DIR}/envprocessor"

if [[ ! -x "${BIN}" ]]; then
  echo "${0} error: binary not found at >${BIN}<, run first: /bin/bash rust/compile.sh"
  exit 1
fi

_TMP="$(mktemp -d)"

trap 'rm -rf "${_TMP:?}"' EXIT

cd "${_TMP}" || exit 1

function fail {
  echo "${0} error: ${1}"
  exit 1
}

function same {
  if [[ "${2}" != "${3}" ]]; then
    cat <<EEE
${0} error: ${1}
expected:
>${2}<
actual:
>${3}<
EEE
    exit 1
  fi
}
