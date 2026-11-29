// The mask: a regex given as a string, tested against the NAME of every environment variable.
// Port of src/source/stringToRegex.ts and produceRegex() of src/source/preprocessor.ts,
// the same string has to select the same variables in both implementations.
//
// Accepted forms (the same as in the TypeScript implementation):
//
//   ^TERM_                     just the source of the regex
//   /^TERM_/                   wrapped in slashes
//   /^term_/i                  wrapped in slashes, with flags
//   /^(A|B)<dollar>/           the dollar character is not allowed (the shell would try to expand it),
//                              the tag <dollar> is replaced with it
//
// Flags: i, m, s do what they do in JavaScript. g, y, d, u, v are accepted and ignored (they make
// no difference for a single test of a name). Anything else is an error, like in JavaScript.
//
// The regex engine is fancy-regex: lookahead, lookbehind and backreferences work. It is not the
// engine of JavaScript, exotic syntax may differ: see README_RUST.md.

use fancy_regex::Regex;

pub struct Mask {
    source: String,
    flags: String,
    regex: Regex,
}

impl Mask {
    /// The same job as produceRegex(): refuses the dollar character, replaces <dollar>, builds the regex.
    pub fn new(mask: &str) -> Result<Mask, String> {
        if mask.contains('$') {
            return Err(
                "mask should not contain '$' character, replace it with <dollar> tag instead"
                    .to_string(),
            );
        }

        string_to_regex(&mask.replace("<dollar>", "$"))
    }

    pub fn is_match(&self, name: &str) -> Result<bool, String> {
        self.regex
            .is_match(name)
            .map_err(|e| format!("testing name >{name}< against mask >{self}< failed: {e}"))
    }
}

/// Printed the way JavaScript prints a RegExp: /source/flags
impl std::fmt::Display for Mask {
    fn fmt(&self, f: &mut std::fmt::Formatter) -> std::fmt::Result {
        write!(f, "/{}/{}", self.source, self.flags)
    }
}

/// Splits the string the way the JavaScript regex /(\\.|[^/])+/g does: into runs of characters
/// separated by slashes, where a slash preceded by a backslash doesn't separate.
fn segments(v: &str) -> Vec<String> {
    let chars: Vec<char> = v.chars().collect();
    let mut list: Vec<String> = Vec::new();
    let mut current = String::new();
    let mut i = 0;

    while i < chars.len() {
        let c = chars[i];

        // "\\." of the JavaScript regex: the dot doesn't match line terminators
        if c == '\\'
            && i + 1 < chars.len()
            && !matches!(chars[i + 1], '\n' | '\r' | '\u{2028}' | '\u{2029}')
        {
            current.push(c);
            current.push(chars[i + 1]);
            i += 2;
            continue;
        }

        if c == '/' {
            if !current.is_empty() {
                list.push(std::mem::take(&mut current));
            }
        } else {
            current.push(c);
        }

        i += 1;
    }

    if !current.is_empty() {
        list.push(current);
    }

    list
}

pub fn string_to_regex(v: &str) -> Result<Mask, String> {
    let th = |msg: String| format!("stringToRegex error: general error: string '{v}' error: {msg}");

    let mut list = segments(v);

    if list.is_empty() || list.len() > 2 {
        return Err(th(format!(
            "Error: param '{v}' should split to one or two segments"
        )));
    }

    let flags = if list.len() == 2 {
        list.pop().unwrap_or_default()
    } else {
        String::new()
    };
    let source = list.pop().unwrap_or_default();

    let mut inline = String::new();
    let mut seen = String::new();

    for flag in flags.chars() {
        if seen.contains(flag) || !"dgimsuvy".contains(flag) {
            return Err(th(format!(
                "SyntaxError: Invalid flags supplied to RegExp constructor '{flags}'"
            )));
        }
        seen.push(flag);

        if "ims".contains(flag) {
            inline.push(flag);
        }
    }

    let pattern = if inline.is_empty() {
        source.clone()
    } else {
        format!("(?{inline}){source}")
    };

    let regex = Regex::new(&pattern).map_err(|e| {
        th(format!(
            "SyntaxError: Invalid regular expression: /{source}/{flags}: {e}"
        ))
    })?;

    Ok(Mask {
        source,
        flags,
        regex,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn d(v: &str) -> (String, String, String) {
        let m = string_to_regex(v).unwrap();
        (m.flags.clone(), m.source.clone(), m.to_string())
    }

    fn t(flags: &str, source: &str, str: &str) -> (String, String, String) {
        (flags.to_string(), source.to_string(), str.to_string())
    }

    // the same cases as tests/stringToRegex.unit.js
    #[test]
    fn the_cases_of_the_typescript_tests() {
        assert_eq!(d("/abc/i"), t("i", "abc", "/abc/i"));
        assert_eq!(d("/abc\\/abcf/i"), t("i", "abc\\/abcf", "/abc\\/abcf/i"));
        assert_eq!(d("/abc/"), t("", "abc", "/abc/"));
        assert_eq!(d("abc"), t("", "abc", "/abc/"));
        assert_eq!(d("/abc"), t("", "abc", "/abc/"));
        assert_eq!(d("abc/"), t("", "abc", "/abc/"));
        assert_eq!(
            d("/\\/(CameraRoll|Screenshot|Videos)\\//"),
            t(
                "",
                "\\/(CameraRoll|Screenshot|Videos)\\/",
                "/\\/(CameraRoll|Screenshot|Videos)\\//"
            )
        );
        assert_eq!(
            d("/\\/(CameraRoll|Screenshot|Videos)\\//is"),
            t(
                "is",
                "\\/(CameraRoll|Screenshot|Videos)\\/",
                "/\\/(CameraRoll|Screenshot|Videos)\\//is"
            )
        );
        assert_eq!(d("/abc\\//i"), t("i", "abc\\/", "/abc\\//i"));
    }

    #[test]
    fn too_many_segments() {
        assert_eq!(
            string_to_regex("/abc/def/i").err().unwrap(),
            "stringToRegex error: general error: string '/abc/def/i' error: Error: param '/abc/def/i' should split to one or two segments"
        );
    }

    #[test]
    fn nothing_to_build_the_regex_from() {
        assert!(string_to_regex("").is_err());
        assert!(string_to_regex("//").is_err());
    }

    #[test]
    fn flags() {
        assert!(string_to_regex("/abc/gi").is_ok());
        assert!(string_to_regex("/abc/x").is_err());
        assert!(string_to_regex("/abc/ii").is_err());
        assert!(Mask::new("/^term_/i")
            .unwrap()
            .is_match("TERM_PROGRAM")
            .unwrap());
        assert!(!Mask::new("/^term_/")
            .unwrap()
            .is_match("TERM_PROGRAM")
            .unwrap());
    }

    #[test]
    fn escaped_slash_is_matched_as_a_slash() {
        assert!(string_to_regex("/a\\/b/").unwrap().is_match("a/b").unwrap());
    }

    #[test]
    fn invalid_regex() {
        assert!(string_to_regex("/(abc/").is_err());
    }

    #[test]
    fn dollar() {
        assert_eq!(
            Mask::new("^TEST$").err().unwrap(),
            "mask should not contain '$' character, replace it with <dollar> tag instead"
        );

        let m = Mask::new("^TEST<dollar>").unwrap();
        assert_eq!(m.to_string(), "/^TEST$/");
        assert!(m.is_match("TEST").unwrap());
        assert!(!m.is_match("TEST_").unwrap());
    }

    #[test]
    fn lookahead() {
        let m = Mask::new("^PUBLIC_(?!SECRET)").unwrap();
        assert!(m.is_match("PUBLIC_URL").unwrap());
        assert!(!m.is_match("PUBLIC_SECRET").unwrap());
    }

    // the same case as "pickEnvironmentVariables basic" in tests/preprocessor.unit.js
    #[test]
    fn prefixes_and_exact_names() {
        let m = Mask::new(
            "/(^PUBLIC_|^FIREBASE_|^(PROJECT_NAME|NODE_API_PORT|GITHUB_SOURCES_PREFIX|GIPHY_API_KEY|PROD)<dollar>)/",
        )
        .unwrap();

        let all = [
            "PUBLIC_",
            "PUBLIC_MORE",
            "PUBLIC",
            "PUBLEC_",
            "PROJECT_NAME",
            "PROJECT_NAME_",
            "NODE_API_PORT",
            "NODE_API_PORT_",
            "GITHUB_SOURCES_PREFIX",
            "GIPHY_API_KEY",
            "PROD",
            "PROD_",
        ];

        let picked: Vec<&str> = all
            .iter()
            .copied()
            .filter(|k| m.is_match(k).unwrap())
            .collect();

        assert_eq!(
            picked,
            [
                "PUBLIC_",
                "PUBLIC_MORE",
                "PROJECT_NAME",
                "NODE_API_PORT",
                "GITHUB_SOURCES_PREFIX",
                "GIPHY_API_KEY",
                "PROD"
            ]
        );
    }
}
