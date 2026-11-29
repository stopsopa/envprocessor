# envprocessor: TypeScript version of the command line tool

[← back to README.md](README.md) (the problem, the solution, the mask, the library for the browser)

The command line tool `envprocessor` generates `preprocessed.js`: the file exposing selected env vars to the browser ([step 1 of README.md](README.md#step-1-generate-preprocessedjs-command-line-tool)).

This page covers its **TypeScript implementation**, installed from npm and executed by node. Pick it when there is node in the place where the app starts.
There is no node there? See the [Rust version](README_RUST.md): one binary without dependencies, the same options, the same generated file.

- [Install](#install)
- [Docker](#docker)
- [Usage](#usage)
  - [Help and version](#help-and-version)
  - [Expose variables matching the mask](#expose-variables-matching-the-mask)
  - [Several output files](#several-output-files)
  - [The mask from an env var](#the-mask-from-an-env-var)
  - [See what is going on: `--verbose`, `--debug`, `--dryrun`](#see-what-is-going-on---verbose---debug---dryrun)
  - [Synthetic env vars: `--enrichModule`](#synthetic-env-vars---enrichmodule)
  - [Variables from `.env` file](#variables-from-env-file)
  - [Register in `package.json`](#register-in-packagejson)
- [Options](#options)
- [Script form - examples](#script-form---examples)

# Install

```bash

npm install envprocessor

yarn add envprocessor

pnpm install envprocessor

```

It must be a regular dependency, not `devDependencies`: it is needed at runtime, in production, when the app starts.

The same package contains the [library for the browser](README.md#step-3-read-the-variables-in-the-browser-library), nothing else has to be installed for it.

Once installed there are few ways to call it:

```bash
# ESM
node node_modules/.bin/envprocessor
node node_modules/envprocessor/dist/esm/cli.js

# CJS
node node_modules/envprocessor/dist/cjs/cli.cjs

# without installing, straight from npm
npx envprocessor
```

With pnpm `node_modules/.bin/envprocessor` is a shell script, not a JavaScript file, so don't put `node` in front of it: call `./node_modules/.bin/envprocessor`. The paths in `node_modules/envprocessor/dist/` work with every package manager.

Needs node 18 or newer.

# Docker

`envprocessor` is a dependency of the project, so it is already in the image together with `node_modules`. The only thing to change is the entrypoint: from the command starting the app

```
FROM node:...

... other stuff in Dockefile

ENTRYPOINT ["npm", "start"]
```

to a shell script which first generates the file:

```bash
# start.sh file

set -e
# this is actually important to forward errors

set -x
# we can also add debug mode (optional)
# that will print every command before executing in the pod log

node node_modules/.bin/envprocessor --mask "^TERM_" dist/preprocessed.js
# add --debug and --verbose flags to command above if you need more details

# then we can just run our app as before
npm run start

```

```
ENTRYPOINT ["sh", "start.sh"]
```

# Usage

The examples below use `npx envprocessor`, replace it with any form from [Install](#install).

## Help and version

```bash
# without any option: prints the version and the help page
npx envprocessor
```

## Expose variables matching the mask

```bash
npx envprocessor --mask "^(TERM_|USER|HOME)" var/preprocessed.js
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
npx envprocessor --mask "^(TERM_|USER|HOME)" var/preprocessed.js var/dist/prep.js
# that will generate two files with the same content: var/preprocessed.js var/dist/prep.js
```

## The mask from an env var

You might also provide the mask using env var injected into the pod during creation if you wish. This way we have to just tell the tool which env var to use to get the mask:

```bash
export MASK="^(TERM_|USER|HOME)"

npx envprocessor --maskEnv "MASK" var/preprocessed.js
```

When both are given `--mask` wins.

## See what is going on: `--verbose`, `--debug`, `--dryrun`

```bash
# --verbose: prints exposed variables and generated files, good to have in the log of the pod
npx envprocessor --mask "^(TERM_|USER|HOME)" --verbose var/preprocessed.js

#   Browser exposed environment variables:
#
#     TERM_PROGRAM : 'vscode'
#     USER         : 'me'
#     HOME         : '/Users/me'
#
#   Generated files:
#
#     - var/preprocessed.js

# --debug: explains every step (where the mask came from, the final regex...) and prints the generated content.
# In debug mode output files are not required, handy for testing the mask:
npx envprocessor --mask "^(TERM_|USER|HOME)" --debug

# --dryrun: does everything except writing the files
npx envprocessor --mask "^(TERM_|USER|HOME)" --verbose --dryrun var/preprocessed.js
```

## Synthetic env vars: `--enrichModule`

`--enrichModule` points to a JavaScript module which gets the object with picked variables and returns the final one: add, change or remove anything.

```bash
npx envprocessor --mask "^(TERM_|USER|HOME)" --verbose --debug \
    --enrichModule node_modules/envprocessor/enrich.js var/preprocessed.js var/dist/prep.js
# that will add some extra env vars by executing custom script
# in this case it is node_modules/envprocessor/enrich.js
# but you can use this one as an template and create your own
```

```js
// enrich.js - ESM (default export) or CommonJS (module.exports), can be async
export default async function (env) {
  env.EXTRA_ENV = "valuexxx";

  return env;
}
```

One can name these "added" env vars a "synthetic env vars".
Because it can be anything you like but those will not exist in original backend environment as real pod env vars.

The same way as you don't expose all env vars from the backend, here you will have env vars which will only exist in the browser.

The path of the module can come from an env var too: `--enrichModuleEnv NAME_OF_THE_ENV_VAR` (`--enrichModule` wins when both are given).

## Variables from `.env` file

You can also process env vars from `.env` file using native `--env-file` or `--env-file-if-exists` of node:

```bash
# try to create .env file
cat <<EEE > .env
ENV_VAR_FROM_DOTENV="from .env file"
EEE

# and then run:
node --env-file=.env node_modules/.bin/envprocessor --mask "^ENV_" --verbose var/from_env.js
```

## Register in `package.json`

```json
{
  "scripts": {
    "preprocessor": "envprocessor --mask '^(TERM_|USER|HOME)' --verbose --debug --enrichModule node_modules/envprocessor/enrich.js var/preprocessed.js var/dist/prep.js"
  }
}
```

```bash
# and then run it (also you can use this style in start.sh above):
npm run preprocessor
```

# Options

```
envprocessor [options] [output files...]
```

| Option                    | What it does                                                                                |
| ------------------------- | ------------------------------------------------------------------------------------------- |
| `--mask <pattern>`        | Regex to match names of env vars, see [the mask](README.md#the-mask).                       |
| `--maskEnv <var>`         | Name of the env var containing the mask. `--mask` wins when both are given.                 |
| `--enrichModule <module>` | Path of a module to change the picked variables.                                            |
| `--enrichModuleEnv <var>` | Name of the env var containing the path of the module. `--enrichModule` wins.               |
| `--dryrun`                | Don't write the files.                                                                      |
| `--debug`                 | Explain every step, print the content of the generated file. Output files are not required. |
| `--verbose`               | Print exposed variables and generated files.                                                |

- `--name value` and `--name=value` both work.
- The mask is required (`--mask` or `--maskEnv`), and at least one output file (except with `--debug`).
- Without any option the help page is printed.
- When something is wrong the tool throws: non zero exit code, nothing more is executed (that is why `set -e` in `start.sh` matters).

# Script form - examples

The package is also a library for node: there is a way to create custom script where you can extend behaviour of envprocessor the way you like, see [examples](examples) directory.

```js
import { getThrow, has } from "envprocessor";

import { saveToFile, pickEnvironmentVariables, produceFileContent, debugString } from "envprocessor/preprocessor";

// Define a mask which can be used to extract subset from all environment variables
const mask = getThrow("ENVPROCESSOR_EXPOSE_ENV_VARS");

// use mask to extract subset of env vars
const envVarFiltered = pickEnvironmentVariables(mask, process.env);

// here you can add some calculated values to envVarFiltered for the browser ("synthetic env vars")

const content = produceFileContent(envVarFiltered);

const files = ["var/preprocessed.js", "var/deep/directory/preprocessed.js"];

files.forEach((file) => {
  saveToFile(file, content);
});

if (has("VERBOSE")) {
  console.log(debugString(envVarFiltered, files));
}
```

`examples/preprocessorMiddleware.js` shows another approach: nothing is written to a file, the content is served by an express middleware.
