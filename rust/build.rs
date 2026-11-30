fn main() {
    println!("cargo:rerun-if-env-changed=ENVPROCESSOR_VERSION");

    // Version comes only from ENVPROCESSOR_VERSION (release workflow sets it to the pushed tag:
    // v1.12.0, the same version the npm package gets).
    // Everything else is "dev".
    let version = match std::env::var("ENVPROCESSOR_VERSION") {
        Ok(val) if !val.trim().is_empty() => val.trim().to_string(),
        _ => "dev".to_string(),
    };

    println!("cargo:rustc-env=ENVPROCESSOR_BUILD_VERSION={version}");
}
