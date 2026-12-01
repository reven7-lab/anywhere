use std::env;
use std::path::{Path, PathBuf};
use std::process::Command;

const GHOSTTY_TAG: &str = "vt-1.0.2";

fn main() {
    println!("cargo:rerun-if-env-changed=ANYWHERE_GHOSTTY_CACHE");

    let target = env::var("TARGET").expect("TARGET environment variable must be set by Cargo");
    let lib_subdir = map_target_dir(&target);
    let cache_dir = resolve_cache_dir();
    let lib_dir = cache_dir.join("lib").join(lib_subdir);
    let archive = lib_dir.join("libghostty-vt.a");

    if !archive.is_file() {
        panic!(
            "Missing prebuilt libghostty-vt static archive at {}. \
             Run scripts/build-libghostty-vt.sh or set ANYWHERE_GHOSTTY_CACHE.",
            archive.display()
        );
    }

    println!("cargo:rerun-if-changed={}", archive.display());
    println!("cargo:rustc-link-search=native={}", lib_dir.display());
    println!("cargo:rustc-link-lib=static=ghostty-vt");
}

fn map_target_dir(target: &str) -> &'static str {
    match target {
        "x86_64-unknown-linux-gnu" => "x86_64-linux-gnu",
        "x86_64-linux-android" => "x86_64-linux-android",
        "aarch64-linux-android" => "aarch64-linux-android",
        "aarch64-apple-ios" => "aarch64-ios",
        "aarch64-apple-ios-sim" => "aarch64-ios-simulator",
        "x86_64-apple-ios" => "x86_64-ios-simulator",
        other => panic!("Unsupported libghostty-vt target triple: {other}"),
    }
}

fn resolve_cache_dir() -> PathBuf {
    if let Ok(dir) = env::var("ANYWHERE_GHOSTTY_CACHE")
        && !dir.is_empty()
    {
        return PathBuf::from(dir);
    }

    let manifest_dir =
        PathBuf::from(env::var("CARGO_MANIFEST_DIR").expect("CARGO_MANIFEST_DIR must be set"));
    let rel = Path::new(".cache").join("libghostty-vt").join(GHOSTTY_TAG);

    for ancestor in manifest_dir.ancestors() {
        let candidate = ancestor.join(&rel);
        if candidate.is_dir() {
            return candidate;
        }
    }

    if let Some(common_root) = git_common_repo_root(&manifest_dir) {
        let candidate = common_root.join(&rel);
        if candidate.is_dir() {
            return candidate;
        }
        return candidate;
    }

    manifest_dir
        .ancestors()
        .nth(3)
        .unwrap_or(&manifest_dir)
        .join(rel)
}

fn git_common_repo_root(dir: &Path) -> Option<PathBuf> {
    let output = Command::new("git")
        .args(["rev-parse", "--path-format=absolute", "--git-common-dir"])
        .current_dir(dir)
        .output()
        .ok()?;
    if !output.status.success() {
        return None;
    }
    let raw = String::from_utf8(output.stdout).ok()?;
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return None;
    }
    Path::new(trimmed).parent().map(Path::to_path_buf)
}
