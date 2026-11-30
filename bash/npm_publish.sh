# Publishes the npm package from the current directory, for the release job of
# .github/workflows/tests.yml (step "Publish to npm"). Not meant to be run by hand.
#
#   /bin/bash bash/npm_publish.sh <version>
#
# example (from the root of the project, package already built, "version" in package.json set):
#   NODE_AUTH_TOKEN="..." /bin/bash bash/npm_publish.sh 1.12.0
#
# What it adds to plain "npm publish":
#   - a version which is already on npm is skipped (exit 0), so the job can be re-run
#   - when npm publish fails, its output is printed as it is and below it an explanation what to
#     do. Needed because npm reports a rejected login in a misleading way:
#       "404 Not Found - PUT https://registry.npmjs.org/<package>"
#     means "token is expired / not allowed to publish", not "package doesn't exist".
#     For that case the instruction how to refresh the secret NPM_TOKEN is printed: in the log
#     of the step, as an error annotation of the run and in the summary of the run.
#
# Authentication, one of (see the top comment of .github/workflows/tests.yml):
#   - NODE_AUTH_TOKEN env var (the workflow passes the secret NPM_TOKEN in it)
#   - Trusted Publisher configured on npmjs.com (OIDC, no token)

VERSION="${1}"

if [[ -z "${VERSION}" ]]; then
  echo "${0} error: usage: /bin/bash bash/npm_publish.sh <version> - got VERSION=>${VERSION}<"
  exit 1
fi

NAME="$(node -p 'require("./package.json").name')"

if [[ -z "${NAME}" ]]; then
  echo "${0} error: can't read the name of the package from >$(pwd)/package.json<"
  exit 1
fi

if [[ "$(npm view "${NAME}@${VERSION}" version 2> /dev/null)" == "${VERSION}" ]]; then
  echo "${NAME}@${VERSION} is already on npm, skipping (re-run of the job)"
  exit 0
fi

LOG="$(mktemp)"

# printed live as it is, and kept in the file to recognise the error
npm publish --access public 2>&1 | tee "${LOG}"
CODE="${PIPESTATUS[0]}"

if [[ "${CODE}" == "0" ]]; then
  rm -f "${LOG}"
  echo "${NAME}@${VERSION} published"
  exit 0
fi

# values for the instruction, defined by GitHub Actions
REPOSITORY="${GITHUB_REPOSITORY:-<owner>/<repository>}"
SERVER="${GITHUB_SERVER_URL:-https://github.com}"
RUN_URL="${SERVER}/${REPOSITORY}/actions/runs/${GITHUB_RUN_ID:-<run id>}"

if [[ -z "${NODE_AUTH_TOKEN}" ]]; then
  TOKEN_STATE="The secret NPM_TOKEN is NOT defined in the repository (or it is empty)."
else
  TOKEN_STATE="The secret NPM_TOKEN is defined, so it is expired, revoked or not allowed to publish this package."
fi

# (read -d '' and not "$(cat <<EEE)" below: bash 3 of macOS can't parse an apostrophe in a heredoc
# inside of $(...). read returns non zero at the end of input, it is expected)

# E404 on PUT, E401, E403, ENEEDAUTH, EOTP: all of them are "npm didn't accept who we are"
if grep -Eq "npm error code (E401|E403|E404|ENEEDAUTH|EOTP)|Access token expired or revoked|requires you to be logged in" "${LOG}"; then

  IFS= read -r -d '' INSTRUCTION <<EEE
npm publish of ${NAME}@${VERSION} was REJECTED BY NPM: NOT AUTHORISED.

The error of npm above is misleading: "404 Not Found - PUT https://registry.npmjs.org/${NAME}"
(or E401 / E403 / ENEEDAUTH) doesn't mean that the package is missing. It means that npm
didn't accept the credentials of this job.

${TOKEN_STATE}

Nothing was published: not the npm package, not the GitHub Release.

HOW TO FIX IT - refresh the secret NPM_TOKEN:

  1. Log in to https://www.npmjs.com as an owner of the package ${NAME}.

  2. Click your avatar (top right) -> "Access Tokens" -> "Generate New Token"
     -> "Granular Access Token" and fill the form:
       - Token name:              anything, e.g. "github actions ${NAME}"
       - Bypass two-factor authentication (2FA):  CHECKED
                                  (without it publishing from CI is refused)
       - Expiration:              as long as npm allows (max 90 days for a token which can
                                  publish, then this procedure has to be repeated)
       - Packages and scopes:     Permissions "Read and write",
                                  "Only select packages and scopes" -> ${NAME}
     -> "Generate token" and copy the token (it is shown only once).

  3. Save it as the secret NPM_TOKEN of the repository:
       ${SERVER}/${REPOSITORY}/settings/secrets/actions
       -> NPM_TOKEN -> edit (or "New repository secret" with the name NPM_TOKEN) -> paste -> save
     or from a terminal:
       gh secret set NPM_TOKEN --repo ${REPOSITORY}
       (asks for the value, paste the token)

  4. Re-run the failed job, no new tag is needed (binaries of this run are reused):
       ${RUN_URL}
       -> "Re-run jobs" -> "Re-run failed jobs"

ALTERNATIVE without any token (nothing expires): Trusted Publisher
  https://www.npmjs.com/package/${NAME}/access -> "Trusted Publisher" -> GitHub Actions:
    Organization or user: ${REPOSITORY%%/*}
    Repository:           ${REPOSITORY##*/}
    Workflow filename:    tests.yml
    Environment name:     (leave empty)
  then re-run the failed job as in step 4.
  Docs: https://docs.npmjs.com/trusted-publishers
EEE

  TITLE="npm publish rejected: refresh the secret NPM_TOKEN"

else

  IFS= read -r -d '' INSTRUCTION <<EEE
npm publish of ${NAME}@${VERSION} FAILED (exit code ${CODE}), see the output of npm above.

It doesn't look like a problem with the npm token. Nothing was published: not the npm
package, not the GitHub Release.

After fixing the cause re-run the failed job, no new tag is needed:
  ${RUN_URL}
  -> "Re-run jobs" -> "Re-run failed jobs"
EEE

  TITLE="npm publish failed"

fi

# 1. log of the step
cat <<EEE

=====================================================================================
${INSTRUCTION}
=====================================================================================

EEE

# 2. error annotation of the run (visible at the top of the page of the run).
#    An annotation is one line: new lines have to be sent as %0A
if [[ -n "${GITHUB_ACTIONS}" ]]; then
  ESCAPED="${INSTRUCTION//'%'/%25}"
  ESCAPED="${ESCAPED//$'\r'/%0D}"
  ESCAPED="${ESCAPED//$'\n'/%0A}"
  echo "::error title=${TITLE}::${ESCAPED}"
fi

# 3. summary of the run
if [[ -n "${GITHUB_STEP_SUMMARY}" ]]; then
  cat <<EEE >> "${GITHUB_STEP_SUMMARY}"
## ${TITLE}

\`\`\`
${INSTRUCTION}
\`\`\`

Output of npm:

\`\`\`
$(cat "${LOG}")
\`\`\`
EEE
fi

rm -f "${LOG}"

echo "${0} error: npm publish of >${NAME}@${VERSION}< failed with exit code >${CODE}<"

exit 1
