# test001: the basic job of the binary.
# Picks the variables matching the mask and writes exactly the expected content, to every given
# file, creating missing directories. --verbose prints the report. Nothing else is exposed.
#
#   /bin/bash rust/tests/test001/test.sh        (needs the binary: /bin/bash rust/compile.sh)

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

# given not in alphabetical order on purpose: the output is ordered by name
OUTPUT="$(env -i TEST_TWO="two" SECRET="hidden" TEST_ONE="one" "${BIN}" --mask "^TEST_" --verbose a.js deep/dir/b.js)"
CODE="${?}"

same "exit code" "0" "${CODE}"

EXPECTED='window.process = {
  env: {
    "TEST_ONE": "one",
    "TEST_TWO": "two"
  }
};'

same "content of a.js" "${EXPECTED}" "$(cat a.js)"
same "content of deep/dir/b.js" "${EXPECTED}" "$(cat deep/dir/b.js)"

EXPECTED_OUTPUT='
  Browser exposed environment variables:
  
    TEST_ONE : '"'"'one'"'"'
    TEST_TWO : '"'"'two'"'"'

  Generated files:

    - a.js
    - deep/dir/b.js'

same "output of --verbose" "${EXPECTED_OUTPUT}" "${OUTPUT}"

# nothing matches: still a valid file
env -i TEST_ONE="one" "${BIN}" --mask "^NOTHING_" empty.js || fail "exit code >${?}< when nothing matches the mask"

same "content of empty.js" 'window.process = {
  env: {}
};' "$(cat empty.js)"

# <dollar>, slashes and flags
env -i TEST="1" TEST_TWO="2" test_three="3" "${BIN}" --mask "/^test(_three)?<dollar>/i" dollar.js || fail "exit code >${?}< for mask with <dollar> and flag i"

same "content of dollar.js" 'window.process = {
  env: {
    "TEST": "1",
    "test_three": "3"
  }
};' "$(cat dollar.js)"

echo "test001 ok"
