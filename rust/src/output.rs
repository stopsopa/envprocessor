// Everything envprocessor produces from the picked variables: content of the generated file,
// the file itself and the report of --verbose.
// Port of the functions of src/source/preprocessor.ts with the same names (snake_case here),
// the output has to be byte for byte what the TypeScript implementation gives.

use serde_json::{Map, Value};
use std::path::Path;

pub type Vars = Map<String, Value>;

/// JSON.stringify(object, null, 2) with every line except the first one indented deeper,
/// so the object sits properly inside of "window.process = { env: ... }".
pub fn serialize_in_prettier_compatible_way(
    vars: &Vars,
    indent_except_first_line: usize,
) -> Result<String, String> {
    if vars.is_empty() {
        return Ok("{}".to_string());
    }

    // to_string_pretty: 2 spaces, "key": value, the same escaping of strings as JSON.stringify
    let json = serde_json::to_string_pretty(vars)
        .map_err(|e| format!("serializing variables to json failed: {e}"))?;

    let pad = " ".repeat(indent_except_first_line);

    Ok(json
        .split('\n')
        .enumerate()
        .map(|(i, line)| {
            if i == 0 {
                line.to_string()
            } else {
                format!("{pad}{line}")
            }
        })
        .collect::<Vec<String>>()
        .join("\n"))
}

/// The same entries ordered by key.
///
/// Compared the way sort() of JavaScript does it (UTF-16 code units, uppercase before lowercase),
/// so both implementations give the same order for any name. Port of sortByKey().
pub fn sort_by_key(vars: &Vars) -> Vars {
    let mut list: Vec<(&String, &Value)> = vars.iter().collect();

    list.sort_by(|a, b| a.0.encode_utf16().cmp(b.0.encode_utf16()));

    list.into_iter()
        .map(|(k, v)| (k.clone(), v.clone()))
        .collect()
}

/// Content of the generated file (preprocessed.js), variables ordered by name
pub fn produce_file_content(vars: &Vars) -> Result<String, String> {
    Ok(format!(
        "window.process = {{\n  env: {}\n}};\n",
        serialize_in_prettier_compatible_way(&sort_by_key(vars), 2)?
    ))
}

pub fn find_widest_key_len(vars: &Vars) -> usize {
    vars.keys().map(|k| k.chars().count()).max().unwrap_or(0)
}

/// Variables as aligned lines:  NAME  : 'value'
pub fn present_extracted_variables(vars: &Vars, indent: usize) -> String {
    let max = find_widest_key_len(vars) + 1;

    let s = " ".repeat(indent);

    let lines: Vec<String> = vars
        .iter()
        .map(|(key, value)| {
            let k = format!("{key}{}", " ".repeat(max - key.chars().count()));

            // only --enrichCommand can bring a value which is not a string
            let v = match value {
                Value::String(v) => v.clone(),
                other => other.to_string(),
            };

            format!("{k}: '{v}'")
        })
        .collect();

    format!("{s}{}", lines.join(&format!("\n{s}")))
}

/// The report printed by --verbose
pub fn debug_string(vars: &Vars, files: &[String]) -> String {
    let list = if files.is_empty() {
        "    none".to_string()
    } else {
        files
            .iter()
            .map(|file| format!("    - {file}"))
            .collect::<Vec<String>>()
            .join("\n")
    };

    format!(
        "\n  Browser exposed environment variables:\n  \n{}\n\n  Generated files:\n\n{list}\n",
        present_extracted_variables(vars, 4)
    )
}

/// Writes the file, missing directories are created
pub fn save_to_file(file: &str, content: &str) -> Result<(), String> {
    if let Some(dir) = Path::new(file).parent() {
        if !dir.as_os_str().is_empty() && !dir.exists() {
            std::fs::create_dir_all(dir).map_err(|e| {
                format!(
                    "creating directory >{}< for file >{file}< failed: {e}",
                    dir.display()
                )
            })?;
        }
    }

    std::fs::write(file, content).map_err(|e| format!("File '{file}' creation failed: {e}"))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn vars(list: &[(&str, &str)]) -> Vars {
        let mut m = Vars::new();
        for (k, v) in list {
            m.insert(k.to_string(), Value::String(v.to_string()));
        }
        m
    }

    fn abcd() -> Vars {
        vars(&[("a", "b"), ("ab", "c"), ("abcd", "e"), ("abc", "d")])
    }

    // the same cases as tests/preprocessor.unit.js

    #[test]
    fn widest_key() {
        assert_eq!(find_widest_key_len(&abcd()), 4);
    }

    #[test]
    fn present() {
        assert_eq!(
            present_extracted_variables(&abcd(), 0),
            "a    : 'b'\nab   : 'c'\nabcd : 'e'\nabc  : 'd'"
        );
        assert_eq!(
            present_extracted_variables(&abcd(), 2),
            "  a    : 'b'\n  ab   : 'c'\n  abcd : 'e'\n  abc  : 'd'"
        );
    }

    #[test]
    fn serialize_empty() {
        assert_eq!(
            serialize_in_prettier_compatible_way(&Vars::new(), 2).unwrap(),
            "{}"
        );
    }

    #[test]
    fn file_content() {
        assert_eq!(
            produce_file_content(&abcd()).unwrap(),
            "window.process = {\n  env: {\n    \"a\": \"b\",\n    \"ab\": \"c\",\n    \"abc\": \"d\",\n    \"abcd\": \"e\"\n  }\n};\n"
        );
        assert_eq!(
            produce_file_content(&Vars::new()).unwrap(),
            "window.process = {\n  env: {}\n};\n"
        );
    }

    #[test]
    fn sorted_like_javascript() {
        // uppercase before underscore before lowercase, U+FF5E before the emoji (UTF-16 code units)
        let sorted = sort_by_key(&vars(&[
            ("b", ""),
            ("\u{1F680}", ""),
            ("_A", ""),
            ("B", ""),
            ("\u{FF5E}", ""),
            ("A_B", ""),
            ("AB", ""),
            ("A", ""),
        ]));
        assert_eq!(
            sorted.keys().collect::<Vec<_>>(),
            ["A", "AB", "A_B", "B", "_A", "b", "\u{1F680}", "\u{FF5E}"]
        );
    }

    #[test]
    fn file_content_escaping() {
        assert_eq!(
            produce_file_content(&vars(&[("A", "q\"b\\s\nn\tt\u{1}é")])).unwrap(),
            "window.process = {\n  env: {\n    \"A\": \"q\\\"b\\\\s\\nn\\tt\\u0001é\"\n  }\n};\n"
        );
    }

    // tests/__snapshots__/preprocessor.unit.js.snap
    #[test]
    fn debug_string_with_files() {
        assert_eq!(
            debug_string(
                &vars(&[("TEST_VAR", "test_value"), ("ANOTHER_VAR", "another_value")]),
                &["/path/to/file1.js".to_string(), "/path/to/file2.js".to_string()]
            ),
            "\n  Browser exposed environment variables:\n  \n    TEST_VAR    : 'test_value'\n    ANOTHER_VAR : 'another_value'\n\n  Generated files:\n\n    - /path/to/file1.js\n    - /path/to/file2.js\n"
        );
    }

    #[test]
    fn debug_string_without_files() {
        assert!(debug_string(&vars(&[("TEST_VAR", "test_value")]), &[])
            .contains("  Generated files:\n\n    none\n"));
    }
}
