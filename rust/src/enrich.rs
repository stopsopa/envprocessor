// --enrichCommand: the counterpart of --enrichModule of the TypeScript implementation.
//
// There is no JavaScript engine in this binary, so instead of a module a shell command is run:
//
//   /bin/sh -c "<command>"
//
//   stdin   the picked variables as one line of json: {"NAME":"value",...}
//   stdout  has to be a json object: the final set of variables (add, change or remove anything)
//   stderr  goes straight to the terminal
//   exit    anything other than 0 stops envprocessor with an error
//
// The command sees the whole environment envprocessor was started with.
//
//   envprocessor --mask "^PUBLIC_" --enrichCommand "jq '. + {BUILD_TIME: (now | todate)}'" out.js
//   envprocessor --mask "^PUBLIC_" --enrichCommand "node enrich.mjs" out.js

use crate::output::Vars;
use serde_json::Value;
use std::io::{Read, Write};
use std::process::{Command, Stdio};

pub fn run(command: &str, vars: &Vars) -> Result<Vars, String> {
    let th = |msg: String| format!("Failed to execute enrichCommand >{command}<: {msg}");

    let mut input = serde_json::to_string(vars)
        .map_err(|e| th(format!("serializing variables to json failed: {e}")))?;
    input.push('\n');

    let mut child = Command::new("/bin/sh")
        .arg("-c")
        .arg(command)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::inherit())
        .spawn()
        .map_err(|e| th(format!("starting /bin/sh failed: {e}")))?;

    // Written from a separate thread: a command which prints a lot before reading its stdin
    // would otherwise block forever (both pipes full). A command which doesn't read stdin at
    // all is fine too, the failed write is ignored.
    let mut stdin = child
        .stdin
        .take()
        .ok_or_else(|| th("stdin of the command is not available".to_string()))?;
    let writer = std::thread::spawn(move || {
        let _ = stdin.write_all(input.as_bytes());
    });

    let mut stdout = String::new();
    let read = child
        .stdout
        .take()
        .ok_or_else(|| th("stdout of the command is not available".to_string()))?
        .read_to_string(&mut stdout);

    let _ = writer.join();

    let status = child
        .wait()
        .map_err(|e| th(format!("waiting for the command failed: {e}")))?;

    read.map_err(|e| th(format!("reading stdout of the command failed: {e}")))?;

    if !status.success() {
        return Err(th(format!("the command failed: {status}")));
    }

    match serde_json::from_str::<Value>(&stdout) {
        Ok(Value::Object(map)) => Ok(map),
        Ok(_) => Err(th(format!(
            "stdout of the command is json, but not an object: >{}<",
            stdout.trim()
        ))),
        Err(e) => Err(th(format!(
            "stdout of the command is not valid json ({e}): >{}<",
            stdout.trim()
        ))),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn vars() -> Vars {
        let mut m = Vars::new();
        m.insert("Z".to_string(), Value::String("1".to_string()));
        m.insert("A".to_string(), Value::String("2".to_string()));
        m
    }

    #[test]
    fn passes_variables_through_keeping_the_order() {
        let out = run("cat", &vars()).unwrap();
        assert_eq!(out.keys().collect::<Vec<_>>(), ["Z", "A"]);
    }

    #[test]
    fn command_which_ignores_stdin() {
        let out = run("echo '{\"ONLY\":\"this\"}'", &vars()).unwrap();
        assert_eq!(serde_json::to_string(&out).unwrap(), "{\"ONLY\":\"this\"}");
    }

    #[test]
    fn errors() {
        assert!(run("exit 3", &vars()).is_err());
        assert!(run("echo not json", &vars()).is_err());
        assert!(run("echo '[1]'", &vars()).is_err());
    }
}
