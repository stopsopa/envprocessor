// generated from template: https://stopsopa.github.io/xx/templates/xx.ts
// github edit  : https://github.com/stopsopa/xx/edit/main/templates/xx.ts

// 🚀 -
// ✅ -
// ⚙️  -
// 🗑️  -
// 🛑 -
// to call other xx commands from inside any xx command use:
//    shopt -s expand_aliases && source ~/.bashrc
// after that just do:
//   xx <command_name>

type Command = {
  // required. Shell script, written to xx_generated.sh and executed with /bin/bash
  command: string;
  // default: name of the command. Shown under the menu for the selected row
  description?: string;
  // default: false = run straight away
  // true = ask "Run command?" first (XX_CONFIRM=false skips the question)
  confirm?: boolean;
  // default: false = executed with /bin/bash as a separate process
  // true = sourced in the current shell (cd, export, source venv/bin/activate stay after it ends)
  source?: boolean;
  // default: 0. Lower goes first: negative = top, positive = bottom
  // commands with the same order stay in the order of this file
  order?: number;
};

type Commands = Record<string, Command>;

type Ctx = {
  // arguments given after the name of the command: xx <name> [args]
  args: string[];
  // directory xx was called in
  cwd: string;
  // path of this file
  configPath: string;
};

export default (setup: Commands, ctx: Ctx): Commands => {
  return {
    help: {
      command: `
source .env

cat <<EEE

  🐙 GitHub: $(git ls-remote --get-url origin | awk '{\$1=\$1};1' | tr -d '\\n' | sed -E 's/git@github\\.com:([^/]+)\\/(.+)\\.git/https:\\/\\/github.com\\/\\1\\/\\2/g')

  test server http://0.0.0.0:\${NODE_API_PORT}
      # uncomment JEST_JUST_TESTS=true for testing without servers

  coverage server http://0.0.0.0:\${JEST_COVERAGE_PORT}

EEE

      `,
      description: "Status of all things",
      confirm: false,
    },
    [`build`]: {
      command: `
set -e
cat <<EEE

npm run build

EEE
read -p "\n      Press enter to continue\n"
npm run build
`,
      description: `npm run build`,
      confirm: false,
    },
    [`tsc`]: {
      command: `
set -e
cat <<EEE

node node_modules/.bin/tsc -p tsconfig.json --noEmit --watch
node node_modules/.bin/tsc -p tsconfig.json --noEmit

EEE
node node_modules/.bin/tsc -p tsconfig.json --noEmit --watch
`,
      description: `tsc --watch`,
      confirm: false,
    },
    [`test`]: {
      command: `

cat <<EEE

node node_modules/.bin/vitest --config vitest.config.ts --coverage run

EEE
`,
      description: `print command to run tests`,
      confirm: false,
    },
    [`coverage`]: {
      command: `
cat <<EEE

    open "file://$(realpath "coverage/index.html")"

EEE
read -p "\n      Press enter to continue\n"
open "file://$(realpath "coverage/index.html")"
`,
      confirm: false,
    },
    [`test server`]: {
      command: `
shopt -s expand_aliases && source ~/.bashrc
COMMANDS="$(cat <<-EOF

xx build
TEST_ONE="one" TEST_TWO="two" node dist/cjs/cli.cjs --mask '^TEST_' examples/preprocessed.js --debug
HOST="0.0.0.0" PORT="8433" node server.js

EOF
)"
echo "\$COMMANDS"

read -p "\n      Press enter to continue\n"
set -e
eval "\$COMMANDS"

`,
      confirm: false,
    },
    [`npm install`]: {
      command: `
set -e
cat <<EEE

/bin/bash bash/swap-files-v2.sh package.json package.dev.json package-lock.json package-lock.dev.json -- npm install

/bin/bash bash/swap-files-v2.sh package.json package.dev.json -- npm install

EEE
read -p "\n      Press enter to continue\n"

/bin/bash bash/swap-files-v2.sh package.json package.dev.json package-lock.json package-lock.dev.json -- npm install

`,
      description: `npm install (with package.dev.json swapped in)`,
      confirm: false,
    },
    [`npm pack`]: {
      command: `
set -e
npm pack
`,
      description: `npm pack`,
      confirm: false,
    },
    [`style:check`]: {
      command: `
set -e
NODE_OPTIONS="" node node_modules/.bin/prettier --config prettier.config.cjs --check .
`,
      description: `prettier --check`,
      confirm: false,
    },
    [`style:fix`]: {
      command: `
set -e
NODE_OPTIONS="" node node_modules/.bin/prettier --config prettier.config.cjs --write .
`,
      description: `prettier --write`,
      confirm: false,
    },
    [`style:list`]: {
      command: `
set -e
NODE_OPTIONS="" node node_modules/.bin/prettier --config prettier.config.cjs --list-different .
`,
      description: `prettier --list-different`,
      confirm: false,
    },
    [`rust compile`]: {
      command: `
set -e
/bin/bash rust/compile.sh
`,
      description: `build the Rust implementation for this machine: rust/bin/<arch>/envprocessor  [rust/compile.sh]`,
    },
    [`rust test`]: {
      command: `
set -e
npm run build
/bin/bash rust/compile.sh
/bin/bash rust/test.sh
`,
      description: `npm run build + compile, then cargo test and rust/tests/test*/test.sh (test002 compares the binary with dist/esm/cli.js)  [rust/test.sh]`,
    },
    [`rust release notes preview`]: {
      command: `
set -e

TAG="\${1:-rust-v0.0.0}"

BIN="\$(/bin/bash rust/compile.sh 2> /dev/null)"

# the same shape the release job gives to rust/bash/release_notes.sh: binaries + SHA256SUMS.txt
TMP="\$(mktemp -d)"
cp "\${BIN}" "\${TMP}/envprocessor-local-build"
(cd "\${TMP}" && shasum -a 256 envprocessor-* > SHA256SUMS.txt)

/bin/bash rust/bash/release_notes.sh "\${TAG}" stopsopa/envprocessor "\${TMP}"

rm -rf "\${TMP:?}"
`,
      description: `print the body of the github release page of the Rust binary. Optional argument: tag, to see its section of rust/changelog.md, e.g. xx "rust release notes preview" rust-v0.1.0`,
    },
    [`rust publish`]: {
      command: `
set -e
/bin/bash rust/tag.sh "\$@"
`,
      description: `create and push new tag rust-vX.Y.Z (choose patch / minor / major, or: xx "rust publish" patch), github actions will build and publish the release of the Rust binary  [rust/tag.sh]`,
    },
    ...setup,
  };
};
