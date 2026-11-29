// Command line arguments, parsed the way node:util parseArgs does it in the TypeScript
// implementation (src/source/generatorArgs.ts: strict, allowPositionals, allowNegative),
// so the same command line works with both:
//
//   --name value      --name=value       option with a value
//   --flag            --no-flag          boolean option, and its negation
//   --                everything after it is an output file, also when it starts with a dash
//   anything else     output file
//
// An unknown option is an error.

#[derive(Debug, Default, PartialEq)]
pub struct Args {
    pub help: bool,
    pub version: bool,
    pub debug: bool,
    pub verbose: bool,
    pub dryrun: bool,
    pub verbose_env: Option<String>,
    pub mask: Option<String>,
    pub mask_env: Option<String>,
    pub enrich_command: Option<String>,
    pub enrich_command_env: Option<String>,
    pub files: Vec<String>,
}

impl Args {
    /// true when no option changes anything: the help page is shown then, like in the
    /// TypeScript implementation (also when only output files are given)
    pub fn nothing_to_do(&self) -> bool {
        !self.debug
            && !self.verbose
            && !self.dryrun
            && self.verbose_env.is_none()
            && self.mask.is_none()
            && self.mask_env.is_none()
            && self.enrich_command.is_none()
            && self.enrich_command_env.is_none()
    }
}

const NO_MODULES: &str = "is an option of the TypeScript implementation (it loads a JavaScript module), this binary has no JavaScript engine. Use --enrichCommand / --enrichCommandEnv instead: a shell command which gets the variables as json on stdin and prints the final json object on stdout, e.g. --enrichCommand \"node enrich.mjs\". See README_RUST.md";

pub fn parse(argv: &[String]) -> Result<Args, String> {
    let mut args = Args::default();
    let mut i = 0;

    while i < argv.len() {
        let arg = &argv[i];
        i += 1;

        if arg == "--" {
            args.files.extend(argv[i..].iter().cloned());
            break;
        }

        if arg == "-h" {
            args.help = true;
            continue;
        }

        if !arg.starts_with('-') || arg == "-" {
            args.files.push(arg.clone());
            continue;
        }

        if !arg.starts_with("--") {
            return Err(format!("Unknown option '{arg}'"));
        }

        let (name, inline) = match arg[2..].split_once('=') {
            Some((name, value)) => (name, Some(value.to_string())),
            None => (&arg[2..], None),
        };

        let (name, negated) = match name.strip_prefix("no-") {
            Some(rest) => (rest, true),
            None => (name, false),
        };

        match name {
            "help" | "version" | "debug" | "verbose" | "dryrun" => {
                if inline.is_some() {
                    return Err(format!("Option '--{name}' does not take an argument"));
                }

                let value = !negated;

                match name {
                    "help" => args.help = value,
                    "version" => args.version = value,
                    "debug" => args.debug = value,
                    "verbose" => args.verbose = value,
                    _ => args.dryrun = value,
                }
            }
            "verboseEnv" | "mask" | "maskEnv" | "enrichCommand" | "enrichCommandEnv"
                if !negated =>
            {
                let value = match inline {
                    Some(value) => value,
                    None => {
                        let value = argv
                            .get(i)
                            .cloned()
                            .ok_or_else(|| format!("Option '--{name} <value>' argument missing"))?;
                        i += 1;
                        value
                    }
                };

                match name {
                    "verboseEnv" => args.verbose_env = Some(value),
                    "mask" => args.mask = Some(value),
                    "maskEnv" => args.mask_env = Some(value),
                    "enrichCommand" => args.enrich_command = Some(value),
                    _ => args.enrich_command_env = Some(value),
                }
            }
            "enrichModule" | "enrichModuleEnv" if !negated => {
                return Err(format!("--{name} {NO_MODULES}"));
            }
            _ => return Err(format!("Unknown option '{arg}'")),
        }
    }

    Ok(args)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn p(list: &[&str]) -> Result<Args, String> {
        parse(&list.iter().map(|s| s.to_string()).collect::<Vec<String>>())
    }

    #[test]
    fn nothing() {
        let a = p(&[]).unwrap();
        assert_eq!(a, Args::default());
        assert!(a.nothing_to_do());
    }

    #[test]
    fn only_files_is_still_nothing_to_do() {
        let a = p(&["a.js", "b.js"]).unwrap();
        assert_eq!(a.files, ["a.js", "b.js"]);
        assert!(a.nothing_to_do());
    }

    #[test]
    fn typical() {
        let a = p(&[
            "--mask",
            "^TERM_",
            "--verbose",
            "a.js",
            "--debug",
            "dir/b.js",
        ])
        .unwrap();
        assert_eq!(a.mask.as_deref(), Some("^TERM_"));
        assert!(a.verbose);
        assert!(a.debug);
        assert!(!a.dryrun);
        assert_eq!(a.files, ["a.js", "dir/b.js"]);
        assert!(!a.nothing_to_do());
    }

    #[test]
    fn equal_sign() {
        let a = p(&["--mask=^A=B", "--maskEnv=MASK"]).unwrap();
        assert_eq!(a.mask.as_deref(), Some("^A=B"));
        assert_eq!(a.mask_env.as_deref(), Some("MASK"));
    }

    #[test]
    fn negation() {
        let a = p(&["--verbose", "--no-verbose", "--no-debug"]).unwrap();
        assert!(!a.verbose);
        assert!(a.nothing_to_do());
    }

    #[test]
    fn double_dash() {
        let a = p(&["--mask", "x", "--", "--verbose", "-a.js"]).unwrap();
        assert!(!a.verbose);
        assert_eq!(a.files, ["--verbose", "-a.js"]);
    }

    #[test]
    fn errors() {
        assert_eq!(
            p(&["--unknown"]).err().unwrap(),
            "Unknown option '--unknown'"
        );
        assert_eq!(p(&["-x"]).err().unwrap(), "Unknown option '-x'");
        assert_eq!(
            p(&["--no-mask"]).err().unwrap(),
            "Unknown option '--no-mask'"
        );
        assert_eq!(
            p(&["--mask"]).err().unwrap(),
            "Option '--mask <value>' argument missing"
        );
        assert_eq!(
            p(&["--debug=1"]).err().unwrap(),
            "Option '--debug' does not take an argument"
        );
        assert!(p(&["--enrichModule", "enrich.js"])
            .err()
            .unwrap()
            .contains("--enrichCommand"));
    }
}
