# test002: the Rust binary and the TypeScript implementation (dist/esm/cli.js, the npm package)
# give byte for byte the same generated file and the same --verbose report for the same
# environment and the same command line. This is what "a port" means here.
#
#   /bin/bash rust/tests/test002/test.sh
#
# Needs:
#   the binary               /bin/bash rust/compile.sh
#   node and dist/esm/cli.js npm run build (xx build)
#
# Without dist/esm/cli.js the test is skipped (exit 0 with a warning), unless
# ENVPROCESSOR_PARITY=required is defined (CI defines it): then it is an error.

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

source "${_DIR}/../_lib.sh"

CLI="${_ROOT}/dist/esm/cli.js"
# the real binary, not a shim of a version manager (asdf, nvm...): a shim doesn't work in the
# empty environment (env -i) the tests run in
NODE="$(node -e 'console.log(process.execPath)' 2> /dev/null)"

if [[ ! -f "${CLI}" || -z "${NODE}" ]]; then
  if [[ "${ENVPROCESSOR_PARITY}" == "required" ]]; then
    fail "ENVPROCESSOR_PARITY=required but file >${CLI}< doesn't exist or node >${NODE}< was not found, run first: npm run build"
  fi

  echo "test002 SKIPPED: >${CLI}< doesn't exist or node was not found (npm run build)"
  exit 0
fi

# the environment both implementations see: awkward values on purpose
function environment {
  env -i \
    TEST_PLAIN="value" \
    OTHER="not exposed" \
    TEST_EMPTY="" \
    TEST_QUOTES="double \" single ' backtick \`" \
    TEST_BACKSLASH="a\\b\\\\c" \
    TEST_MULTILINE="line one
line two	tab" \
    TEST_UNICODE="zażółć gęślą jaźń 🚀" \
    TEST_HTML="</script><b>&amp;" \
    TEST_LONG_NAME_OF_THE_VARIABLE="x" \
    PUBLIC_URL="https://example.com/?a=1&b=2" \
    test_lowercase="lower" \
    TEST_="shorter name, defined after longer ones" \
    TEST_A_B="underscore sorts after uppercase letters" \
    TEST_AB="x" \
    TEST_MASK="/^(TEST_PLAIN|PUBLIC_URL)<dollar>/" \
    "${@}"
}

function compare {
  local NAME="${1}"
  shift

  mkdir -p "rust_${NAME}" "ts_${NAME}"

  (cd "rust_${NAME}" && environment "${BIN}" "${@}" > stdout.txt 2> stderr.txt; echo "${?}" > code.txt)
  (cd "ts_${NAME}" && environment "${NODE}" "${CLI}" "${@}" > stdout.txt 2> stderr.txt; echo "${?}" > code.txt)

  same "case >${NAME}<: exit code of rust (expected) and typescript (actual), stderr of rust: >$(cat "rust_${NAME}/stderr.txt")<" "$(cat "rust_${NAME}/code.txt")" "$(cat "ts_${NAME}/code.txt")"

  local FILE
  while IFS= read -r FILE; do
    if [[ ! -f "rust_${NAME}/${FILE}" ]]; then
      fail "case >${NAME}<: typescript created file >${FILE}<, rust didn't"
    fi

    cmp "ts_${NAME}/${FILE}" "rust_${NAME}/${FILE}" || {
      diff "ts_${NAME}/${FILE}" "rust_${NAME}/${FILE}"
      fail "case >${NAME}<: file >${FILE}< of typescript (<) and rust (>) differ"
    }
  done <<< "$(cd "ts_${NAME}" && find . -type f ! -name stderr.txt | sort)"

  same "case >${NAME}<: list of created files" "$(cd "ts_${NAME}" && find . -type f | sort)" "$(cd "rust_${NAME}" && find . -type f | sort)"

  echo "  case ${NAME}: the same"
}

compare prefix --mask "^TEST_" out.js
compare verbose --mask "^TEST_" --verbose out.js deep/dir/out.js
compare case_insensitive --mask "/^test_/i" --verbose out.js
compare dollar --mask "/(^PUBLIC_|^(TEST_PLAIN|TEST_EMPTY)<dollar>)/" --verbose out.js
compare mask_env --maskEnv TEST_MASK --verbose out.js
compare mask_wins_over_mask_env --maskEnv TEST_MASK --mask "^PUBLIC_" --verbose out.js
compare nothing_matches --mask "^NOTHING_" --verbose out.js
compare equal_sign --mask=^TEST_PLAIN out.js
compare lookahead --mask "^TEST_(?!HTML)" out.js
compare escaped_slash --mask "/^TEST\\/|^PUBLIC_/" out.js

echo "test002 ok"
