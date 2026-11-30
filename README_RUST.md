# envprocessor: Rust version of the command line tool

[← back to README.md](README.md) (the problem, the solution, the mask, the library for the browser)

The command line tool `envprocessor` generates `preprocessed.js`: the file exposing selected env vars to the browser ([step 1 of README.md](README.md#step-1-generate-preprocessedjs-command-line-tool)).

This page covers its **Rust implementation**: one binary without dependencies, downloaded from the release page. Pick it when there is no node in the place where the app starts: nginx serving a static frontend, a server written in Go, Python, PHP...
There is node there anyway? The [TypeScript version](README_TS.md) from npm does the same job: the same options, the same generated file.

- [Install](#install)
  - [1. Download and verify](#1-download-and-verify)
  - [2. Install](#2-install)
- [Docker](#docker)
- [Usage](#usage)
  - [Help and version](#help-and-version)
  - [Expose variables matching the mask](#expose-variables-matching-the-mask)
  - [Several output files](#several-output-files)
  - [The mask from an env var](#the-mask-from-an-env-var)
  - [See what is going on: `--verbose`, `--debug`, `--dryrun`](#see-what-is-going-on---verbose---debug---dryrun)
  - [Synthetic env vars](#synthetic-env-vars)
  - [Variables from `.env` file](#variables-from-env-file)
  - [Register in `package.json`](#register-in-packagejson)
- [Options](#options)
- [Differences from the TypeScript version](#differences-from-the-typescript-version)
- [Update](#update)
- [Development](#development)

# Install

Binaries exist for:

| File                            | Platform                                                               |
| ------------------------------- | ---------------------------------------------------------------------- |
| `envprocessor-darwin-arm64`     | macOS, Apple Silicon                                                   |
| `envprocessor-linux-x64`        | Linux x64, glibc (Debian, Ubuntu...)                                   |
| `envprocessor-linux-arm64`      | Linux arm64, glibc (Debian, Ubuntu...)                                 |
| `envprocessor-linux-x64-musl`   | Linux x64, static: Alpine and any other distribution or Docker image   |
| `envprocessor-linux-arm64-musl` | Linux arm64, static: Alpine and any other distribution or Docker image |

For a Docker image go straight to [Docker](#docker).

## 1. Download and verify

Go to [GitHub Releases](https://github.com/stopsopa/envprocessor/releases), open the release you want (the latest normally) and run the block of your platform. It creates a new temporary directory, `cd`s into it, downloads the binary there as `envprocessor` and verifies its sha256 checksum.

The binary and the [npm package](README_TS.md) are released together under the same version, so `envprocessor v1.12.0` from the release page and `envprocessor@1.12.0` from npm behave the same. Releases `v1.11.2` and older are from before the binary existed: they have no files to download.

The verification has to end with `envprocessor: OK`. Then come back here, **in the same terminal** (you are in the directory with the downloaded file).

Checksums of all binaries of a release are also attached to it as `SHA256SUMS.txt`.

Or build it instead of downloading: `/bin/bash rust/compile.sh` gives `rust/bin/<arch>/envprocessor`, see [Development](#development).

## 2. Install

In the directory with the downloaded file:

```sh
mkdir -p ~/.envprocessor
mv envprocessor ~/.envprocessor/
chmod 755 ~/.envprocessor/envprocessor

# check that it runs: the version and the help page
~/.envprocessor/envprocessor --version
~/.envprocessor/envprocessor --help
```

Add the directory to `PATH` in the startup file of your shell. Run **one** of the two blocks: the first is for zsh (`~/.zshrc`), the second for bash (`~/.bashrc`). It is safe to run it again: when the lines are already there (the comment `# envprocessor - https://github.com/stopsopa/envprocessor` is what is looked for), nothing is added:

```sh
if grep -qF '# envprocessor - https://github.com/stopsopa/envprocessor' ~/.zshrc 2> /dev/null; then
  echo "already in ~/.zshrc, nothing added"
else
  cat <<'EEE' >> ~/.zshrc

# envprocessor - https://github.com/stopsopa/envprocessor
export PATH="${HOME}/.envprocessor:${PATH}"
EEE
  echo "added to ~/.zshrc"
fi
```

```sh
if grep -qF '# envprocessor - https://github.com/stopsopa/envprocessor' ~/.bashrc 2> /dev/null; then
  echo "already in ~/.bashrc, nothing added"
else
  cat <<'EEE' >> ~/.bashrc

# envprocessor - https://github.com/stopsopa/envprocessor
export PATH="${HOME}/.envprocessor:${PATH}"
EEE
  echo "added to ~/.bashrc"
fi
```

Open a **new terminal** and check that it works, without any path:

```sh
envprocessor --version
envprocessor --help
```

The file can live anywhere, `~/.envprocessor` is only a suggestion: it only has to be found through `PATH`. On a server `/usr/local/bin/envprocessor` is the usual place.

The binary needs nothing else: no node, no configuration file. (`/bin/sh` only when [`--enrichCommand`](#synthetic-env-vars) is used.)

# Docker

This is the place the binary was made for. Use the static binary (`...-musl`), it works in every Linux image: Alpine, Debian, distroless...

Every release page has ready `ADD` lines for it, with the checksum of that release (section "Dockerfile"). Docker downloads the file and refuses to build when the checksum doesn't match, so nothing has to be installed in the image for downloading (`curl`, `wget`) or verifying:

```dockerfile
FROM nginx:alpine

# copy both values from the release page: the checksum and the url (here v1.12.0, x64)
ADD --checksum=sha256:<sha256 of envprocessor-linux-x64-musl from the release page> --chmod=755 \
  https://github.com/stopsopa/envprocessor/releases/download/v1.12.0/envprocessor-linux-x64-musl \
  /usr/local/bin/envprocessor

COPY dist /usr/share/nginx/html
COPY start.sh /start.sh

ENTRYPOINT ["sh", "/start.sh"]
```

For an arm64 image use `envprocessor-linux-arm64-musl` and its checksum. (`ADD --checksum` needs BuildKit, the default builder of Docker since version 23.)

And the entrypoint: a shell script which first generates the file and then starts what the image was starting before:

```bash
# start.sh file

set -e
# this is actually important to forward errors

set -x
# we can also add debug mode (optional)
# that will print every command before executing in the pod log

envprocessor --mask "^PUBLIC_" /usr/share/nginx/html/preprocessed.js
# add --debug and --verbose flags to command above if you need more details

# then we can just run our app as before
exec nginx -g "daemon off;"
```

`preprocessed.js` is generated every time the container starts, from the env vars of that container, so one image serves DEV, STAGING and PROD.

# Usage

## Help and version

```bash
# without any option: prints the version and the help page
envprocessor

envprocessor --help
envprocessor --version
```

## Expose variables matching the mask

```bash
envprocessor --mask "^(TERM_|USER|HOME)" var/preprocessed.js
# mask above is just an example, probably you will not want to expose USER env var ...
```

Every env var with the name matching [the mask](README.md#the-mask) lands in the generated file:

```js
// var/preprocessed.js
window.process = {
  env: {
    TERM_PROGRAM: "vscode",
    USER: "me",
    HOME: "/Users/me",
  },
};
```

Directories which don't exist are created.

## Several output files

```bash
envprocessor --mask "^(TERM_|USER|HOME)" var/preprocessed.js var/dist/prep.js
# that will generate two files with the same content: var/preprocessed.js var/dist/prep.js
```

## The mask from an env var

You might also provide the mask using env var injected into the pod during creation if you wish. This way we have to just tell the tool which env var to use to get the mask:

```bash
export MASK="^(TERM_|USER|HOME)"

envprocessor --maskEnv "MASK" var/preprocessed.js
```

When both are given `--mask` wins.

## See what is going on: `--verbose`, `--debug`, `--dryrun`

```bash
# --verbose: prints exposed variables and generated files, good to have in the log of the pod
envprocessor --mask "^(TERM_|USER|HOME)" --verbose var/preprocessed.js

#   Browser exposed environment variables:
#
#     TERM_PROGRAM : 'vscode'
#     USER         : 'me'
#     HOME         : '/Users/me'
#
#   Generated files:
#
#     - var/preprocessed.js

# --verboseEnv: the same, but only when given env var is defined (any value, also empty).
# The log is switched on from the environment, without changing start.sh:
envprocessor --mask "^(TERM_|USER|HOME)" --verboseEnv ENVPROCESSOR_VERBOSE var/preprocessed.js

# --debug: explains every step (where the mask came from, the final regex...) and prints the generated content.
# In debug mode output files are not required, handy for testing the mask:
envprocessor --mask "^(TERM_|USER|HOME)" --debug

# --dryrun: does everything except writing the files
envprocessor --mask "^(TERM_|USER|HOME)" --verbose --dryrun var/preprocessed.js
```

## Synthetic env vars

One can name env vars which are added only for the browser "synthetic env vars": they can be anything you like, but they don't exist in the original backend environment as real pod env vars.

The same way as you don't expose all env vars from the backend, here you will have env vars which will only exist in the browser.

**The simple way** needs no special option. The tool reads the environment it is started in, so define the variable right before the call, in `start.sh`:

```bash
PUBLIC_STARTED_AT="$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
PUBLIC_HOSTNAME="$(hostname)" \
  envprocessor --mask "^PUBLIC_" --verbose var/preprocessed.js
```

**`--enrichCommand`** is for everything else: changing or removing picked variables, values which are not strings. It is the counterpart of `--enrichModule` of the TypeScript version, but instead of a JavaScript module (there is no JavaScript engine in the binary) it takes a shell command, executed with `/bin/sh -c`:

- on **stdin** the command gets the picked variables as one line of json: `{"NAME":"value",...}`
- on **stdout** it has to print a json object: the final set of variables
- its stderr goes to the terminal, exit code other than 0 stops `envprocessor` with an error
- it sees the whole environment `envprocessor` was started with

```bash
# with jq
envprocessor --mask "^(TERM_|USER|HOME)" --verbose --debug \
    --enrichCommand "jq '. + {EXTRA_ENV: \"valuexxx\"} | del(.USER)'" var/preprocessed.js var/dist/prep.js

# with any program able to read and print json, also your own script
envprocessor --mask "^(TERM_|USER|HOME)" --enrichCommand "python3 enrich.py" var/preprocessed.js
```

```python
# enrich.py
import json, sys

env = json.load(sys.stdin)

env["EXTRA_ENV"] = "valuexxx"

json.dump(env, sys.stdout)
```

The command can come from an env var too: `--enrichCommandEnv NAME_OF_THE_ENV_VAR` (`--enrichCommand` wins when both are given).

## Variables from `.env` file

The binary reads only the environment, so load the file into it with the shell first. In a subshell, to not leave the variables in your terminal:

```bash
# try to create .env file
cat <<EEE > .env
ENV_VAR_FROM_DOTENV="from .env file"
EEE

# and then run:
(set -a; . ./.env; set +a; envprocessor --mask "^ENV_" --verbose var/from_env.js)
```

`set -a` exports every variable defined after it, `. ./.env` executes the file as a shell script (so it has to be written in the syntax of the shell: `NAME="value"`, no spaces around `=`).

## Register in `package.json`

When the project has `package.json` (the frontend is built with node, but served without it) and the binary is in `PATH`:

```json
{
  "scripts": {
    "preprocessor": "envprocessor --mask '^(TERM_|USER|HOME)' --verbose --debug var/preprocessed.js var/dist/prep.js"
  }
}
```

```bash
npm run preprocessor
```

Don't install the npm package `envprocessor` in the same project just for this: `npm run` puts `node_modules/.bin` in front of `PATH`, so the script above would run the TypeScript version. (Installing it for the [library for the browser](README.md#step-3-read-the-variables-in-the-browser-library) is fine, then call the binary with its full path: `/usr/local/bin/envprocessor`.)

# Options

```
envprocessor [options] [output files...]
```

| Option                      | What it does                                                                                 |
| --------------------------- | -------------------------------------------------------------------------------------------- |
| `--mask <pattern>`          | Regex to match names of env vars, see [the mask](README.md#the-mask).                        |
| `--maskEnv <var>`           | Name of the env var containing the mask. `--mask` wins when both are given.                  |
| `--enrichCommand <command>` | Shell command to change the picked variables, see [Synthetic env vars](#synthetic-env-vars). |
| `--enrichCommandEnv <var>`  | Name of the env var containing the command. `--enrichCommand` wins.                          |
| `--dryrun`                  | Don't write the files.                                                                       |
| `--debug`                   | Explain every step, print the content of the generated file. Output files are not required.  |
| `--verbose`                 | Print exposed variables and generated files.                                                 |
| `--verboseEnv <var>`        | Like `--verbose`, when the env var with this name is defined.                                |
| `--help`                    | Help page.                                                                                   |
| `--version`                 | Version: `envprocessor v0.1.0` (`envprocessor dev` for a local build).                       |

- `--name value` and `--name=value` both work. `--` ends the options: everything after it is an output file.
- The mask is required (`--mask` or `--maskEnv`), and at least one output file (except with `--debug`).
- Without any option the help page is printed.
- Exit code: `0` success, `1` error. An error is one line on stderr, `envprocessor error: ...`, and nothing more is executed (that is why `set -e` in `start.sh` matters).

# Differences from the TypeScript version

The generated file is byte for byte the same (the tests compare the two implementations, `rust/tests/test002`), and so is the report of `--verbose`. What differs:

| TypeScript version                           | Rust version                                                                                  |
| -------------------------------------------- | --------------------------------------------------------------------------------------------- |
| `--enrichModule`, `--enrichModuleEnv`        | `--enrichCommand`, `--enrichCommandEnv` (the old names stop with an error saying what to use) |
| help only when no option is given            | also `--help`, and `--version`                                                                |
| no `--verboseEnv` in practice                | `--verboseEnv` works                                                                          |
| error: a thrown exception with a stack trace | error: one line on stderr                                                                     |
| regex engine of JavaScript                   | regex engine of Rust ([fancy-regex](https://github.com/fancy-regex/fancy-regex))              |
| also a library (`envprocessor/preprocessor`) | only the command line tool                                                                    |

About the regex engine: everything a mask normally uses works the same, including lookahead, lookbehind and backreferences (`^PUBLIC_(?!SECRET)`). Flags `i`, `m`, `s` do what they do in JavaScript; `g`, `y`, `d`, `u`, `v` are accepted and ignored. Exotic syntax can differ (e.g. `\d` and `\w` are Unicode aware here), for names of env vars it makes no difference.

# Update

There is no self update: repeat [Install](#install) with a newer release, the new file replaces the old one. In a Dockerfile change the tag in the url and the checksum.

# Development

The source is in the directory [rust](rust) of this repository. Needs [cargo](https://rustup.rs); node only for the comparison with the TypeScript version (`rust/tests/test002`) and for the picker of `tags.sh`.

```
rust/src/main.rs              the flow, help page (the top comment describes the layout of src/)
rust/compile.sh               builds rust/bin/<arch>/envprocessor for this machine, version "dev"
rust/test.sh                  cargo test + rust/tests/test*/test.sh
rust/tests/                   end to end tests of the compiled binary, each described at its top
changelog.md                  one section per release, copied to the release page
tags.sh                       creates and pushes the next tag vX.Y.Z = starts the release
bash/release_notes.sh         generates the body of the release page (download blocks, checksums)
.github/workflows/tests.yml   CI and the release
```

All of it is in the [xx](https://github.com/stopsopa/xx) menu of the repository (`xx.ts`):

```sh
xx "rust compile"                       # /bin/bash rust/compile.sh
xx "rust test"                          # npm run build + compile + /bin/bash rust/test.sh
xx "release notes preview" v1.12.0      # body of the release page, without releasing
xx publish                              # /bin/bash tags.sh
```

## CI

`.github/workflows/tests.yml`, one run per push, for both implementations:

| Pushed             | Jobs                                                                                                                                 |
| ------------------ | ------------------------------------------------------------------------------------------------------------------------------------ |
| any branch, any PR | `test` (TypeScript: node 18, 20, 22), `rust-test` → `build-matrix` (binaries for all platforms, to prove they build), `github-pages` |
| a tag `vX.Y.Z`     | `test`, `rust-test` → `build-matrix`, and when all of them passed: `release`                                                         |

Nothing is published when anything fails.

## Creating a release

One release publishes both implementations with the same version: the npm package and the binaries. It is created only by a pushed tag `vX.Y.Z`:

1. Add section `## vX.Y.Z` for the new version to `changelog.md` and commit it. The release workflow copies that section to the top of the release page.

2. Preview the release page if you like: `xx "release notes preview" vX.Y.Z`

3. Create and push the tag:

   ```sh
   xx publish                     # choose patch / minor / major from a list
   /bin/bash tags.sh patch        # or directly: patch, minor, major
   ```

   It takes the highest existing `vX.Y.Z` tag and increments it. Before asking for confirmation it warns when: there are uncommitted changes (they will not be in the release), current commit is not pushed, `changelog.md` has no section for the new tag.

What happens next, in GitHub Actions:

1. Tests of both implementations, then binaries for all five platforms are compiled. The tag is embedded as the version (`envprocessor --version` → `envprocessor v1.12.0`).
2. `SHA256SUMS.txt` is generated: sha256 checksum of every binary.
3. `bash/release_notes.sh` generates the release page: the section from `changelog.md`, how to install from npm, for each binary a block of commands downloading it and verifying its checksum, `ADD --checksum=...` lines for a Dockerfile and the table of all checksums.
4. The npm package is built and published with the version of the tag (`version` in `package.json` is not maintained by hand, the tag is the version).
5. The GitHub Release `vX.Y.Z` is published with the binaries and `SHA256SUMS.txt` attached.

When a step of `release` fails (an expired npm token for example), fix the cause and re-run the job: a version which is already on npm is skipped.

Publishing to npm needs one of: a [Trusted Publisher](https://docs.npmjs.com/trusted-publishers) configured on npmjs.com for this repository and the workflow file `tests.yml` (nothing to keep secret, nothing expires), or the repository secret `NPM_TOKEN`.
