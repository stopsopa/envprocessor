# test003: everything around the basic job.
# --maskEnv, --verboseEnv, --dryrun, --debug, --enrichCommand / --enrichCommandEnv, --help,
# --version, and the errors: each one is a single line on stderr and exit code 1, no file written.
#
#   /bin/bash rust/tests/test003/test.sh        (needs the binary: /bin/bash rust/compile.sh)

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

# ---- help and version

OUTPUT="$("${BIN}")" || fail "no arguments: exit code is not 0"
[[ "${OUTPUT}" == *"Usage: envprocessor"* ]] || fail "no arguments: help page not printed >${OUTPUT}<"

OUTPUT="$("${BIN}" --help)" || fail "--help: exit code is not 0"
[[ "${OUTPUT}" == *"--enrichCommand"* ]] || fail "--help: help page not printed >${OUTPUT}<"

OUTPUT="$("${BIN}" --version)" || fail "--version: exit code is not 0"
[[ "${OUTPUT}" =~ ^envprocessor\ (dev|v[0-9]+\.[0-9]+\.[0-9]+)$ ]] || fail "--version: unexpected output >${OUTPUT}<"

# ---- --maskEnv

env -i MASK="^TEST_" TEST_ONE="one" OTHER="x" "${BIN}" --maskEnv MASK mask_env.js || fail "--maskEnv: exit code >${?}<"

same "--maskEnv: content of mask_env.js" 'window.process = {
  env: {
    "TEST_ONE": "one"
  }
};' "$(cat mask_env.js)"

# ---- --verboseEnv: verbose only when the variable is defined (also when it is empty)

OUTPUT="$(env -i TEST_ONE="one" "${BIN}" --mask "^TEST_" --verboseEnv VERBOSE v.js)"
same "--verboseEnv with the variable not defined: output" "" "${OUTPUT}"

OUTPUT="$(env -i TEST_ONE="one" VERBOSE="" "${BIN}" --mask "^TEST_" --verboseEnv VERBOSE v.js)"
[[ "${OUTPUT}" == *"TEST_ONE : 'one'"* ]] || fail "--verboseEnv with the variable defined: no report >${OUTPUT}<"

# ---- --dryrun: nothing written

OUTPUT="$(env -i TEST_ONE="one" "${BIN}" --mask "^TEST_" --dryrun dry.js)" || fail "--dryrun: exit code is not 0"
[[ ! -e dry.js ]] || fail "--dryrun: file dry.js was created"
same "--dryrun: output" "envprocessor debug: saving file >dry.js< - skipped due to --dryrun mode" "${OUTPUT}"

# ---- --debug: no file needed, content printed

OUTPUT="$(env -i TEST_ONE="one" "${BIN}" --mask "^TEST_<dollar>" --debug)" || fail "--debug without files: exit code is not 0"
[[ "${OUTPUT}" == *"final mask after transforming to regex is >/^TEST_\$/<"* ]] || fail "--debug: final mask not printed >${OUTPUT}<"
[[ "${OUTPUT}" == *"final processed.js file content: >window.process = {"* ]] || fail "--debug: content not printed >${OUTPUT}<"

# ---- --enrichCommand: gets json on stdin, its stdout is the final set (ordered by name afterwards)

cat <<'EEE' > enrich.sh
# adds one variable to the json object it gets on stdin: {"A":"b"} -> {"A":"b","EXTRA_ENV":"..."}
INPUT="$(cat)"
echo "${INPUT%\}},\"EXTRA_ENV\":\"from ${SOURCE_OF_EXTRA}\"}"
EEE

env -i TEST_ONE="one" SOURCE_OF_EXTRA="enrich.sh" "${BIN}" --mask "^TEST_" --enrichCommand "/bin/sh enrich.sh" enrich.js || fail "--enrichCommand: exit code >${?}<"

same "--enrichCommand: content of enrich.js" 'window.process = {
  env: {
    "EXTRA_ENV": "from enrich.sh",
    "TEST_ONE": "one"
  }
};' "$(cat enrich.js)"

env -i TEST_ONE="one" SOURCE_OF_EXTRA="env" ENRICH="/bin/sh enrich.sh" "${BIN}" --mask "^TEST_" --enrichCommandEnv ENRICH enrich_env.js || fail "--enrichCommandEnv: exit code >${?}<"

same "--enrichCommandEnv: content of enrich_env.js" 'window.process = {
  env: {
    "EXTRA_ENV": "from env",
    "TEST_ONE": "one"
  }
};' "$(cat enrich_env.js)"

# ---- errors: exit code 1, one line "envprocessor error: ..." on stderr, nothing on stdout, no file

function error {
  local NAME="${1}"
  local EXPECTED="${2}"
  shift 2

  local STDOUT
  STDOUT="$(env -i TEST_ONE="one" "${BIN}" "${@}" 2> stderr.txt)"
  local CODE="${?}"

  same "error >${NAME}<: exit code" "1" "${CODE}"
  same "error >${NAME}<: stdout" "" "${STDOUT}"
  same "error >${NAME}<: number of lines on stderr" "1" "$(wc -l < stderr.txt | tr -d ' ')"

  if [[ "$(cat stderr.txt)" != "envprocessor error: "*"${EXPECTED}"* ]]; then
    fail "error >${NAME}<: stderr >$(cat stderr.txt)< doesn't contain >${EXPECTED}<"
  fi

  [[ ! -e error.js ]] || fail "error >${NAME}<: file error.js was created"
}

error "no mask" "mask was not defined, use either --maskEnv or --mask" --verbose error.js
error "no files" "at least one positional argument must be defined" --mask "^TEST_"
error "dollar in mask" "replace it with <dollar> tag instead" --mask '^TEST_$' error.js
error "invalid regex" "Invalid regular expression" --mask "^(TEST_" error.js
error "invalid flag" "Invalid flags" --mask "/^TEST_/x" error.js
error "maskEnv not defined" "fetching value of NOT_DEFINED failed, env var is not defined" --maskEnv NOT_DEFINED error.js
error "unknown option" "Unknown option '--unknown'" --mask "^TEST_" --unknown error.js
error "enrichModule" "Use --enrichCommand" --mask "^TEST_" --enrichModule enrich.js error.js
error "enrich command fails" "the command failed" --mask "^TEST_" --enrichCommand "exit 3" error.js
error "enrich command prints no json" "is not valid json" --mask "^TEST_" --enrichCommand "echo hello" error.js
error "file can't be written" "creation failed" --mask "^TEST_" enrich.sh/error.js

echo "test003 ok"
