// envprocessor (Rust): the command line tool of https://github.com/stopsopa/envprocessor as one
// binary without dependencies, for places where there is no node (e.g. an nginx container
// serving a static frontend).
//
// It does one thing: picks the environment variables whose NAME matches the mask and writes them
// to a JavaScript file which the page loads before the bundle:
//
//   envprocessor --mask "^PUBLIC_" --verbose dist/preprocessed.js
//
//   // dist/preprocessed.js
//   window.process = {
//     env: {
//       "PUBLIC_API_URL": "https://api.example.com"
//     }
//   };
//
// It is a port of the TypeScript implementation (src/source/cli.ts, the npm package): the same
// options, the same mask, byte for byte the same generated file (rust/tests/ compares the two).
// The differences:
//   - --enrichModule / --enrichModuleEnv (a JavaScript module) don't exist here,
//     --enrichCommand / --enrichCommandEnv (a shell command, see enrich.rs) do the same job
//   - --verboseEnv works (in the TypeScript implementation its result is overwritten by --verbose)
//   - --help shows the help page, --version the version
//   - an error is one line on stderr ("envprocessor error: ..."), exit code 1
//   - no "gen" subcommand
//
// Layout:
//   args.rs     command line arguments
//   mask.rs     the mask: string -> regex
//   output.rs   content of the generated file, saving it, the report of --verbose
//   enrich.rs   --enrichCommand
//   build.rs    version: ENVPROCESSOR_VERSION env at compile time, otherwise "dev"
//
// Documentation for users: README_RUST.md in the root of the repository.

mod args;
mod enrich;
mod mask;
mod output;

use serde_json::Value;

const VERSION: &str = env!("ENVPROCESSOR_BUILD_VERSION");

fn credit() -> String {
    format!("envprocessor {VERSION} (rust)")
}

fn help() -> String {
    format!(
        r#"
{}

  Exposes selected environment variables to the browser: writes those whose NAME matches
  the mask to a JavaScript file (window.process = {{ env: {{ ... }} }}).

  Usage: envprocessor [options] [output files...]

  Options:
    --mask <pattern>           Regex to match names of environment variables: "^PUBLIC_", "/^public_/i"
                               The dollar character is not allowed, write <dollar> instead: "^(A|B)<dollar>"
    --maskEnv <var>            Name of the environment variable containing the mask (--mask wins)
    --enrichCommand <command>  Shell command to change the picked variables: gets them as json
                               on stdin, has to print the final json object on stdout
    --enrichCommandEnv <var>   Name of the environment variable containing the command (--enrichCommand wins)
    --dryrun                   Don't write the files
    --debug                    Explain every step, print the content of the generated file
    --verbose                  Print picked variables and generated files
    --verboseEnv <var>         Like --verbose, when the environment variable with this name is defined
    --help                     Show this page
    --version                  Show version

  Examples:
    envprocessor --mask "^PUBLIC_" --verbose dist/preprocessed.js
    envprocessor --maskEnv EXPOSE_ENV_VARS dist/preprocessed.js public/preprocessed.js
    envprocessor --mask "^PUBLIC_" --debug --dryrun

  https://github.com/stopsopa/envprocessor/blob/main/README_RUST.md
"#,
        credit()
    )
}

fn log(msg: &str) {
    println!("envprocessor debug: {msg}");
}

/// Value of the environment variable. Defined and empty is still defined.
fn env(name: &str) -> Option<String> {
    std::env::var_os(name).map(|v| v.to_string_lossy().into_owned())
}

fn on_off(value: bool) -> &'static str {
    if value {
        "enabled"
    } else {
        "disabled"
    }
}

/// --name wins over --nameEnv, the same way for the mask and for the enrich command
fn direct_or_env(
    debug: bool,
    name: &str,
    direct: &Option<String>,
    name_env: &str,
    from_env: &Option<String>,
) -> Result<Option<String>, String> {
    let mut value: Option<String> = None;

    if let Some(var) = from_env {
        if debug {
            log(&format!("--{name_env} argument given >{var}<"));
        }

        let found = env(var)
            .ok_or_else(|| format!("fetching value of {var} failed, env var is not defined"))?;

        if debug {
            log(&format!("extracted value >{found}< from env var >{var}<"));
        }

        value = Some(found);
    } else if debug {
        log(&format!("--{name_env} argument is not defined"));
    }

    if let Some(given) = direct {
        if debug {
            log(&format!("--{name} argument given >{given}<"));
        }

        value = Some(given.clone());
    } else if debug {
        log(&format!("--{name} argument is not defined"));
    }

    Ok(value)
}

fn run(argv: &[String]) -> Result<(), String> {
    let args = args::parse(argv)?;

    if args.version {
        println!("envprocessor {VERSION}");

        return Ok(());
    }

    if args.help || args.nothing_to_do() {
        println!("{}", help());

        return Ok(());
    }

    let debug = args.debug;

    if debug {
        log(&format!("--debug mode is {}", on_off(debug)));
    }

    let mask = direct_or_env(debug, "mask", &args.mask, "maskEnv", &args.mask_env)?
        .ok_or("mask was not defined, use either --maskEnv or --mask")?;

    let mask = mask::Mask::new(&mask)?;

    if debug {
        log(&format!(
            "final mask after transforming to regex is >{mask}<"
        ));
    }

    // not checked in debug mode: the rest of the configuration can be tested without writing anything
    if !debug && args.files.is_empty() {
        return Err("at least one positional argument must be defined to specify output file(s). Or specify --debug to skip this check for now to test rest of the configuration".to_string());
    }

    let mut verbose = args.verbose;

    if let Some(var) = &args.verbose_env {
        let defined = env(var).is_some();

        if debug {
            log(&format!("--verboseEnv argument given >{var}<"));
            log(&format!(
                "env var >{var}< is {}",
                if defined { "defined" } else { "not defined" }
            ));
        }

        verbose = verbose || defined;
    } else if debug {
        log("--verboseEnv argument is not defined");
    }

    if debug {
        log(&format!("final --verbose mode is {}", on_off(verbose)));
        log(&format!("final --dryrun mode is {}", on_off(args.dryrun)));
    }

    let enrich_command = direct_or_env(
        debug,
        "enrichCommand",
        &args.enrich_command,
        "enrichCommandEnv",
        &args.enrich_command_env,
    )?;

    if debug {
        log(&format!(
            "final enrichCommand is >{}<",
            enrich_command.as_deref().unwrap_or("null")
        ));
    }

    let mut vars = output::Vars::new();

    for (name, value) in std::env::vars_os() {
        let name = name.to_string_lossy().into_owned();

        if mask.is_match(&name)? {
            vars.insert(name, Value::String(value.to_string_lossy().into_owned()));
        }
    }

    if let Some(command) = &enrich_command {
        if debug {
            log(&format!("executing enrichCommand >{command}<"));
        }

        vars = enrich::run(command, &vars)?;
    }

    // ordered by name: the generated file and the report of --verbose don't depend on the order
    // of the environment
    let vars = output::sort_by_key(&vars);

    let content = output::produce_file_content(&vars)?;

    for file in &args.files {
        if args.dryrun {
            log(&format!(
                "saving file >{file}< - skipped due to --dryrun mode"
            ));
        } else {
            output::save_to_file(file, &content)?;
        }
    }

    if verbose {
        println!("{}", output::debug_string(&vars, &args.files));
    }

    if debug {
        println!("final processed.js file content: >{content}<");
    }

    Ok(())
}

fn main() {
    let argv: Vec<String> = std::env::args_os()
        .skip(1)
        .map(|a| a.to_string_lossy().into_owned())
        .collect();

    if let Err(msg) = run(&argv) {
        eprintln!("envprocessor error: {msg}");

        std::process::exit(1);
    }
}
