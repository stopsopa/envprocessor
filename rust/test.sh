# Tests of the Rust implementation of envprocessor:
#   1. cargo test                    unit tests (mask, arguments, generated content, enrich command)
#   2. rust/tests/test*/test.sh      end to end tests of the compiled binary, each describes itself
#                                    in the comment at its top. test002 compares the binary with
#                                    the TypeScript implementation (needs "npm run build" before,
#                                    skipped with a warning without it)
#
#   /bin/bash rust/compile.sh && /bin/bash rust/test.sh       (from any directory)
#   xx "rust test"                                            (both steps through the xx menu)
#
# The binary has to be compiled first (rust/compile.sh), this script doesn't do it.
# One test alone: /bin/bash rust/tests/test001/test.sh
# Exit code 0 only when everything passed.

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

GREEN=$'\033[32m'
RED=$'\033[31m'
YELLOW=$'\033[33m'
RESET=$'\033[0m'

cat <<EEE
${YELLOW}=== cargo test ===${RESET}

EEE

cargo test --manifest-path "${_DIR}/Cargo.toml"

if [[ "${?}" -ne 0 ]]; then
  echo "${0} error: cargo test failed"
  exit 1
fi

cat <<EEE

${YELLOW}=== end to end tests ===${RESET}

EEE

TOTAL=0
PASSED=0
FAILED=0

for TEST_SCRIPT in "${_DIR}"/tests/test*/test.sh; do
  TEST_NAME="$(basename "$(dirname "${TEST_SCRIPT}")")"

  TOTAL=$((TOTAL + 1))

  OUTPUT="$(/bin/bash "${TEST_SCRIPT}" 2>&1)"
  STATUS="${?}"

  if [[ "${STATUS}" -eq 0 ]]; then
    PASSED=$((PASSED + 1))
    echo "${TEST_NAME}: ${GREEN}PASS${RESET}"
  else
    FAILED=$((FAILED + 1))
    echo "${TEST_NAME}: ${RED}FAIL (exit code ${STATUS})${RESET}"
  fi

  if [[ -n "${OUTPUT}" ]]; then
    echo "${OUTPUT}"
  fi

  echo ""
done

cat <<EEE
Total tests: ${TOTAL}
Passed: ${PASSED}
Failed: ${FAILED}
EEE

if [[ "${FAILED}" -gt 0 ]]; then
  echo "${0} error: ${RED}some tests failed${RESET}"
  exit 1
fi

echo "${GREEN}All tests passed successfully!${RESET}"
