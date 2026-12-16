use std::collections::HashSet;
use std::path::Path;
use std::process::{Command, Stdio};

use anyhow::{Context, Result, bail};
use clap::Args;
use toml_edit::{DocumentMut, Item, TableLike, Value, value};

use crate::changelog::write_changelog_file;
use crate::component::{COMPONENTS, Component, detect, find};
use crate::cpu_codegen::{PARAMS_VERYL_REL, gen_param};
use crate::util::{capture, package_version};

const DOC_COMPONENT: &str = "doc";

pub(crate) const FIRMWARE_VERSIONED_CRATES: &[&str] = &["autd3-cpu-wire", "autd3-cpu-fw"];

const LOCK_WORKSPACES: &[&str] = &[
    ".",
    "bindings/ffi",
    "bindings/python",
    "console",
    "doc/codes/rust",
    "extras/autd3-rs-emulator",
    "extras/autd3-rs-pattern-holo-wgpu",
    "firmware/cpu/board",
    "recipes/nucleo-f439zi-embassy",
    "simulator",
];

#[derive(Args)]
pub(crate) struct BumpVersionCmd {
    #[arg(
        help = "Component to bump: software, python, cs, unity, simulator, console, firmware, or doc"
    )]
    component: Option<String>,
    #[arg(help = "Version to bump to")]
    version: Option<String>,
    #[arg(long, help = "Leave CHANGELOG.md untouched")]
    no_changelog: bool,
}

pub(crate) fn run_bump_version(root: &Path, cmd: &BumpVersionCmd) -> Result<()> {
    if cmd.component.as_deref() == Some(DOC_COMPONENT) {
        return {
            let version = cmd.version.as_deref();
            let raw = match version {
                Some(v) => v.to_string(),
                None => version_from_branch(root, find("software")?)?,
            };
            let core = parse_version(&raw)?;
            let [major, minor, patch] = version_parts(&core)?;
            let slug = format!("{major}.{minor}.x");
            if patch != 0 {
                let changed = crate::doc::sync_snapshot_versions(root, &slug)?;
                if changed == 0 {
                    println!("The {slug} snapshot already records the current component versions");
                    return Ok(());
                }
                println!("Updated {changed} page(s) in the {slug} snapshot -> {core}");
                println!();
                println!("Next (do these manually after reviewing the diff):");
                println!("  git add doc/src/content/docs/{slug} 'doc/src/content/docs/*/{slug}'");
                return Ok(());
            }
            if !crate::doc::add_version(root, &slug)? {
                return Ok(());
            }
            println!();
            println!("Next (do these manually after reviewing the diff):");
            println!(
                "  git add doc/astro.config.mjs doc/.gitignore doc/src/content/versions/{slug}.json   # the guard requires a tracked config"
            );
            println!(
                "  cargo xtask doc build                    # generates doc/src/content/docs/{slug}/"
            );
            println!(
                "  cargo xtask doc freeze-version {slug}    # inlines codes + tracks the snapshot"
            );
            println!("  git add doc/");
            Ok(())
        };
    }
    let component = if let Some(name) = cmd.component.as_deref() {
        find(name).ok().with_context(|| {
            let known = COMPONENTS
                .iter()
                .map(|c| c.name)
                .chain([DOC_COMPONENT])
                .collect::<Vec<_>>()
                .join(", ");
            format!("unknown component `{name}` (known: {known})")
        })?
    } else {
        let stem = release_stem(root)?;
        detect(&stem).map(|(c, _)| c).with_context(|| {
            format!("branch `release/{stem}` matches no known release component")
        })?
    };
    let raw = match cmd.version.as_deref() {
        Some(v) => v.to_string(),
        None => version_from_branch(root, component)?,
    };
    let core = parse_version(&raw)?;
    let tag = format!("{}{core}", component.tag_prefix);

    match component.name {
        "software" => {
            fn replace_json_string_value(line: &str, new: &str) -> String {
                let Some(colon) = line.find(':') else {
                    return line.to_string();
                };
                let (key, rest) = line.split_at(colon + 1);
                let Some(open) = rest.find('"') else {
                    return line.to_string();
                };
                let after_open = open + 1;
                let Some(rel_close) = rest[after_open..].find('"') else {
                    return line.to_string();
                };
                let close = after_open + rel_close;
                format!("{key}{}\"{new}\"{}", &rest[..open], &rest[close + 1..])
            }

            bump_cargo_toml(&root.join("Cargo.toml"), &core)?;
            bump_cargo_toml(&root.join("bindings/ffi/Cargo.toml"), &core)?;
            bump_cargo_toml(&root.join("bindings/python/Cargo.toml"), &core)?;
            let py_root = root.join("bindings/python");
            let mut dirs: Vec<_> = std::fs::read_dir(&py_root)
                .with_context(|| format!("reading {}", py_root.display()))?
                .filter_map(Result::ok)
                .map(|e| e.path())
                .collect();
            dirs.sort();
            let manifests: Vec<_> = dirs
                .iter()
                .map(|dir| dir.join("pyproject.toml"))
                .filter(|path| path.is_file())
                .collect();
            if manifests.is_empty() {
                bail!("no pyproject.toml found under {}", py_root.display());
            }
            let mut siblings = HashSet::new();
            for path in &manifests {
                let text = std::fs::read_to_string(path)
                    .with_context(|| format!("reading {}", path.display()))?;
                let doc: DocumentMut = text
                    .parse()
                    .with_context(|| format!("parsing {}", path.display()))?;
                let name = doc
                    .get("project")
                    .and_then(Item::as_table_like)
                    .and_then(|project| project.get("name"))
                    .and_then(Item::as_str)
                    .with_context(|| format!("missing `project.name` in {}", path.display()))?;
                siblings.insert(name.to_owned());
            }
            for path in &manifests {
                edit_toml(path, |doc| {
                    let project = doc
                        .get_mut("project")
                        .and_then(Item::as_table_like_mut)
                        .with_context(|| {
                            format!("missing [project] table in {}", path.display())
                        })?;
                    project.insert("version", value(&core));
                    if let Some(dynamic) = project.get_mut("dynamic").and_then(Item::as_array_mut) {
                        dynamic.retain(|v| v.as_str() != Some("version"));
                        if dynamic.is_empty() {
                            project.remove("dynamic");
                        }
                    }
                    let Some(dependencies) =
                        project.get_mut("dependencies").and_then(Item::as_array_mut)
                    else {
                        return Ok(());
                    };
                    for dep in dependencies.iter_mut() {
                        let Some(spec) = dep.as_str() else { continue };
                        let name = spec
                            .split(|c: char| "<>=!~ [;".contains(c))
                            .next()
                            .unwrap_or(spec);
                        if siblings.contains(name) {
                            let prefix = dep
                                .decor()
                                .prefix()
                                .and_then(|r| r.as_str())
                                .unwrap_or("")
                                .to_owned();
                            let suffix = dep
                                .decor()
                                .suffix()
                                .and_then(|r| r.as_str())
                                .unwrap_or("")
                                .to_owned();
                            *dep = toml_edit::Value::from(format!("{name}=={core}"))
                                .decorated(prefix.as_str(), suffix.as_str());
                        }
                    }
                    Ok(())
                })?;
            }
            let props = root.join("bindings/csharp/Directory.Build.props");
            let text = std::fs::read_to_string(&props)
                .with_context(|| format!("reading {}", props.display()))?;
            let open = "<Version>";
            let close = "</Version>";
            let start = text
                .find(open)
                .with_context(|| format!("`{open}` not found in {}", props.display()))?
                + open.len();
            let end = text[start..]
                .find(close)
                .with_context(|| format!("`{close}` not found in {}", props.display()))?
                + start;
            let new = format!("{}{core}{}", &text[..start], &text[end..]);
            std::fs::write(&props, new).with_context(|| format!("writing {}", props.display()))?;
            let path = root.join("bindings/csharp/src/AUTD3.Core/Native.cs");
            let parts = version_parts(&core)?;
            let text = std::fs::read_to_string(&path)
                .with_context(|| format!("reading {}", props.display()))?;
            let mut out = text;
            for (name, value) in ["Major", "Minor", "Patch"].into_iter().zip(parts) {
                if value > 0x3FF {
                    bail!(
                        "version component {value} does not fit in the 10-bit C ABI version field"
                    );
                }
                let prefix = format!("internal const ushort {name} = ");
                let start = out
                    .find(&prefix)
                    .with_context(|| format!("`{prefix}` not found in {}", props.display()))?
                    + prefix.len();
                let end = out[start..]
                    .find(';')
                    .with_context(|| format!("unterminated `{prefix}` in {}", props.display()))?
                    + start;
                out = format!("{}{value}{}", &out[..start], &out[end..]);
            }
            std::fs::write(&path, out).with_context(|| format!("writing {}", props.display()))?;
            bump_cargo_toml(&root.join("extras/autd3-rs-emulator/Cargo.toml"), &core)?;
            let holo_wgpu = root.join("extras/autd3-rs-pattern-holo-wgpu/Cargo.toml");
            edit_toml(&holo_wgpu, |doc| {
                set_package_version(doc, &holo_wgpu, &core)?;
                for table in ["dependencies", "dev-dependencies", "build-dependencies"] {
                    if let Some(deps) = doc.get_mut(table).and_then(Item::as_table_like_mut) {
                        bump_autd3_deps(deps, &core);
                    }
                }
                Ok(())
            })?;
            bump_package_version(&root.join("simulator/Cargo.toml"), &core)?;
            bump_console(root, &core)?;
            let pins = crate::doc::rewrite_crate_version(root, &core)?;
            println!("Updated crate version pins in {pins} doc page(s)/README(s) -> {core}");
            let unity_root = root.join("bindings/unity");
            let mut dirs: Vec<_> = std::fs::read_dir(&unity_root)
                .with_context(|| format!("reading {}", unity_root.display()))?
                .filter_map(Result::ok)
                .map(|e| e.path())
                .filter(|p| p.is_dir())
                .collect();
            dirs.sort();
            let dep_prefix = format!("\"{}", crate::unity::PKG_PREFIX);
            let mut count = 0usize;
            for dir in dirs {
                let path = dir.join("package.json");
                if !root.join("bindings/csharp/Directory.Build.props").is_file() {
                    continue;
                }
                let text = std::fs::read_to_string(&path)
                    .with_context(|| format!("reading {}", props.display()))?;
                let mut out = String::with_capacity(text.len());
                for line in text.lines() {
                    let trimmed = line.trim_start();
                    if trimmed.starts_with("\"version\":")
                        || trimmed.starts_with(dep_prefix.as_str())
                    {
                        out.push_str(&replace_json_string_value(line, &core));
                    } else {
                        out.push_str(line);
                    }
                    out.push('\n');
                }
                std::fs::write(&path, out)
                    .with_context(|| format!("writing {}", props.display()))?;
                count += 1;
            }
            if count == 0 {
                bail!("no package.json found under {}", unity_root.display());
            }
            let pages = crate::doc::rewrite_unity_version(root, &core)?;
            println!("Updated Unity package version in {pages} doc page(s) -> {core}");
            println!("Updated Unity version -> {core} ({count} package.json, incl. sibling deps)");
            println!(
                "Updated software version -> {core} (crates, ffi, python, csharp, unity, emulator, holo-wgpu, simulator, console)"
            );
        }
        "python" | "cs" | "unity" => bail!(
            "`{}` shares the software version; run `cargo xtask bump-version software <x.y.z>`",
            component.name
        ),
        "simulator" => {
            bump_package_version(&root.join("simulator/Cargo.toml"), &core)?;
            println!("Updated simulator version -> {core}");
        }
        "console" => {
            bump_console(root, &core)?;
            println!("Updated console version -> {core}");
        }
        "firmware" => {
            let [major, minor, patch] = version_parts(&core)?;
            let params = root.join(PARAMS_VERYL_REL);
            let mut text = std::fs::read_to_string(&params)
                .with_context(|| format!("reading {}", params.display()))?;
            for (key, val) in [
                ("VersionNumMajor: bit<8> = 8'd", major),
                ("VersionNumMinor: bit<8> = 8'd", minor),
                ("VersionNumPatch: bit<8> = 8'd", patch),
            ] {
                let span = digits_span(&text, key)?;
                text = format!("{}{val}{}", &text[..span.start], &text[span.end..]);
            }
            std::fs::write(&params, text)
                .with_context(|| format!("writing {}", params.display()))?;
            let veryl_toml = root.join("firmware/fpga/Veryl.toml");
            edit_toml(&veryl_toml, |doc| {
                doc.get_mut("project")
                    .and_then(Item::as_table_like_mut)
                    .with_context(|| {
                        format!("missing [project] table in {}", veryl_toml.display())
                    })?
                    .insert("version", value(&core));
                Ok(())
            })?;
            crate::fpga::veryl_build(&root.join("firmware/fpga"))?;
            gen_param(root)?;
            bump_package_version(&root.join("firmware/cpu/fw/Cargo.toml"), &core)?;
            bump_package_version(&root.join("firmware/cpu/wire/Cargo.toml"), &core)?;
            bump_package_version(&root.join("firmware/cpu/board/Cargo.toml"), &core)?;
            let workspace = root.join("Cargo.toml");
            for dep in FIRMWARE_VERSIONED_CRATES {
                edit_toml(&workspace, |doc| {
                    let item = doc
                        .get_mut("workspace")
                        .and_then(|w| w.get_mut("dependencies"))
                        .and_then(Item::as_table_like_mut)
                        .and_then(|deps| deps.get_mut(dep))
                        .with_context(|| {
                            format!(
                                "missing [workspace.dependencies] `{dep}` in {}",
                                workspace.display()
                            )
                        })?;
                    let inline = item.as_inline_table_mut().with_context(|| {
                        format!("workspace dependency `{dep}` is not an inline table")
                    })?;
                    inline.insert("version", Value::from(&core));
                    Ok(())
                })?;
            }
            let pages = crate::doc::rewrite_firmware_series(root, &format!("{major}.{minor}"))?;
            println!("Updated firmware version in {pages} doc page(s) -> {major}.{minor}.x");
            println!(
                "Updated firmware version (fw/wire/board Cargo.toml + params.veryl + Veryl.toml, regenerated params.sv and fpga_params.rs) -> {core}"
            );
        }
        other => bail!("no version-bump implementation for component `{other}`"),
    }

    let mut refreshed = Vec::new();
    for rel in LOCK_WORKSPACES {
        let dir = root.join(rel);
        let lock = dir.join("Cargo.lock");
        if !lock.is_file() {
            continue;
        }
        let before = std::fs::read_to_string(&lock)
            .with_context(|| format!("reading {}", lock.display()))?;
        if !resolve(&dir, true)? && !resolve(&dir, false)? {
            bail!("`cargo update --workspace` failed in {}", dir.display());
        }
        let after = std::fs::read_to_string(&lock)
            .with_context(|| format!("reading {}", lock.display()))?;
        if before != after {
            refreshed.push(format!("{rel}/Cargo.lock"));
        }
    }
    if refreshed.is_empty() {
        println!("Every Cargo.lock already records the new version");
    } else {
        println!(
            "Refreshed {} Cargo.lock file(s) (git add them together with the version bump):",
            refreshed.len()
        );
        for path in &refreshed {
            println!("  {path}");
        }
    }

    if cmd.no_changelog {
        println!("Skipped CHANGELOG.md (--no-changelog).");
    } else {
        write_changelog_file(root, "CHANGELOG.md")?;
        println!("Generated CHANGELOG.md for {tag}");
    }

    println!();
    println!("Next (do these manually after reviewing the diff):");
    {
        let name: &str = component.name;
        match name {
            "software" => {
                println!("  cargo xtask rust build         # check the bump builds");
                println!("  cargo xtask ffi build");
                println!("  cargo xtask py build");
                println!("  cargo xtask emulator build");
                println!("  cargo xtask holo-wgpu build");
                println!("  cargo xtask simulator build");
                println!("  cargo xtask console build");
                println!(
                    "  git add Cargo.toml Cargo.lock CHANGELOG.md bindings/ffi/Cargo.toml bindings/ffi/Cargo.lock bindings/python/Cargo.toml bindings/python/Cargo.lock 'bindings/python/*/pyproject.toml' bindings/csharp/Directory.Build.props bindings/csharp/src/AUTD3.Core/Native.cs extras/autd3-rs-emulator/Cargo.toml extras/autd3-rs-emulator/Cargo.lock extras/autd3-rs-pattern-holo-wgpu/Cargo.toml extras/autd3-rs-pattern-holo-wgpu/Cargo.lock simulator/Cargo.toml simulator/Cargo.lock recipes/nucleo-f439zi-embassy/Cargo.lock console/Cargo.toml console/Cargo.lock console/dist.toml 'bindings/unity/*/package.json' doc/src/content/docs"
                );
            }
            "simulator" => {
                println!("  cargo xtask simulator build    # check the bump builds");
                println!("  git add simulator/Cargo.toml simulator/Cargo.lock CHANGELOG.md");
            }
            "console" => {
                println!("  cargo xtask console build      # check the bump builds");
                println!(
                    "  git add console/Cargo.toml console/Cargo.lock console/dist.toml doc/src/content/docs CHANGELOG.md"
                );
            }
            "firmware" => {
                println!("  cargo xtask rust build         # check the bump builds");
                println!("  cargo xtask cpu build");
                println!(
                    "  git add firmware/fpga/Veryl.toml firmware/fpga/rtl/sources_1/new/headers/params.veryl firmware/fpga/rtl/sources_1/new/headers/params.sv firmware/cpu/fw/src/fpga_params.rs firmware/cpu/fw/Cargo.toml firmware/cpu/wire/Cargo.toml firmware/cpu/board/Cargo.toml firmware/cpu/board/Cargo.lock recipes/nucleo-f439zi-embassy/Cargo.lock Cargo.toml Cargo.lock doc/src/content/docs CHANGELOG.md"
                );
            }
            _ => {}
        }
    };
    if matches!(component.name, "software" | "console" | "firmware") {
        let purpose = if component.name == "software" && core.ends_with(".0") {
            "freeze the outgoing doc version series"
        } else {
            "sync the live doc version snapshot"
        };
        println!();
        println!("Then, to {purpose}");
        println!("  cargo xtask bump-version doc");
        println!();
    }
    println!("  git commit -m \"chore: release {tag}\"");
    Ok(())
}

fn resolve(dir: &Path, offline: bool) -> Result<bool> {
    let mut command = Command::new("cargo");
    command.args(["update", "--workspace"]);
    if offline {
        command.arg("--offline");
    }
    let status = command
        .current_dir(dir)
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status()
        .with_context(|| format!("failed to spawn `cargo update` in {}", dir.display()))?;
    Ok(status.success())
}

fn version_from_branch(root: &Path, component: &Component) -> Result<String> {
    let stem = release_stem(root)?;
    stem.strip_prefix(component.tag_prefix)
        .map(str::to_string)
        .with_context(|| {
            format!(
                "branch `release/{stem}` does not start with `{}`; pass the version explicitly",
                component.tag_prefix
            )
        })
}

fn release_stem(root: &Path) -> Result<String> {
    let branch = capture("git", &["rev-parse", "--abbrev-ref", "HEAD"], root)?;
    branch
        .strip_prefix("release/")
        .map(str::to_string)
        .with_context(|| {
            format!(
                "must be on a `release/<prefix><x.y.z>` branch to infer the version (current: `{branch}`)"
            )
        })
}

fn parse_version(version: &str) -> Result<String> {
    let parts: Vec<&str> = version.split('.').collect();
    let numeric = parts
        .iter()
        .all(|p| !p.is_empty() && p.bytes().all(|b| b.is_ascii_digit()));
    if !numeric {
        bail!("invalid version `{version}`: components must be non-empty and numeric");
    }
    if parts.len() != 3 {
        bail!(
            "invalid version `{version}`: expected major.minor.patch, got {} components",
            parts.len()
        );
    }
    Ok(version.to_string())
}

fn bump_console(root: &Path, version: &str) -> Result<()> {
    bump_package_version(&root.join("console/Cargo.toml"), version)?;
    bump_package_version(&root.join("console/dist.toml"), version)?;
    let pages = crate::doc::rewrite_console_version(root, version)?;
    println!("Updated console release link in {pages} doc page(s) -> console-v{version}");
    Ok(())
}

fn version_parts(version: &str) -> Result<[u32; 3]> {
    let core = version.split(['-', '+']).next().unwrap_or(version);
    let mut it = core.split('.');
    let mut out = [0u32; 3];
    for slot in &mut out {
        *slot = it
            .next()
            .context("missing version component")?
            .parse()
            .context("non-numeric version component")?;
    }
    Ok(out)
}

fn edit_toml(path: &Path, edit: impl FnOnce(&mut DocumentMut) -> Result<()>) -> Result<()> {
    let text =
        std::fs::read_to_string(path).with_context(|| format!("reading {}", path.display()))?;
    let mut doc: DocumentMut = text
        .parse()
        .with_context(|| format!("parsing {}", path.display()))?;
    edit(&mut doc)?;
    std::fs::write(path, doc.to_string()).with_context(|| format!("writing {}", path.display()))
}

fn bump_autd3_deps(deps: &mut dyn TableLike, version: &str) {
    for (key, item) in deps.iter_mut() {
        let name = key.get();
        if !name.starts_with("autd3-") || FIRMWARE_VERSIONED_CRATES.contains(&name) {
            continue;
        }
        if let Some(inline) = item.as_inline_table_mut() {
            if inline.contains_key("version") {
                inline.insert("version", Value::from(version));
            }
        } else if item.as_str().is_some() {
            *item = value(version);
        }
    }
}

fn set_package_version(doc: &mut DocumentMut, path: &Path, version: &str) -> Result<()> {
    let package = doc
        .get_mut("package")
        .and_then(Item::as_table_like_mut)
        .with_context(|| format!("missing [package] table in {}", path.display()))?;
    package.insert("version", value(version));
    Ok(())
}

fn bump_cargo_toml(path: &Path, version: &str) -> Result<()> {
    edit_toml(path, |doc| {
        let package = doc
            .get_mut("workspace")
            .and_then(Item::as_table_like_mut)
            .and_then(|w| w.get_mut("package"))
            .and_then(Item::as_table_like_mut)
            .with_context(|| format!("missing [workspace.package] table in {}", path.display()))?;
        package.insert("version", value(version));

        if let Some(deps) = doc
            .get_mut("workspace")
            .and_then(|w| w.get_mut("dependencies"))
            .and_then(Item::as_table_like_mut)
        {
            bump_autd3_deps(deps, version);
        }
        Ok(())
    })
}

fn bump_package_version(path: &Path, version: &str) -> Result<()> {
    edit_toml(path, |doc| set_package_version(doc, path, version))
}

pub(crate) fn firmware_series(root: &Path) -> Result<String> {
    let version = package_version(&root.join("firmware/cpu/fw/Cargo.toml"))?;
    let [major, minor, _] = version_parts(&version)?;

    let params = root.join(PARAMS_VERYL_REL);
    let text = std::fs::read_to_string(&params)
        .with_context(|| format!("reading {}", params.display()))?;
    let fpga_major = read_digits_after(&text, "VersionNumMajor: bit<8> = 8'd")?;
    let fpga_minor = read_digits_after(&text, "VersionNumMinor: bit<8> = 8'd")?;

    if (major, minor) != (fpga_major, fpga_minor) {
        bail!(
            "CPU firmware version {major}.{minor}.x (firmware/cpu/fw/Cargo.toml) and FPGA firmware \
             version {fpga_major}.{fpga_minor}.x (params.veryl) disagree; run `cargo xtask bump-version firmware <version>`"
        );
    }
    Ok(format!("{major}.{minor}"))
}

fn digits_span(content: &str, key: &str) -> Result<std::ops::Range<usize>> {
    let pos = content
        .find(key)
        .with_context(|| format!("`{key}` not found"))?;
    let start = pos + key.len();
    let len = content[start..]
        .find(|c: char| !c.is_ascii_digit())
        .with_context(|| format!("no digits after `{key}`"))?;
    Ok(start..start + len)
}

fn read_digits_after(content: &str, key: &str) -> Result<u32> {
    content[digits_span(content, key)?]
        .parse()
        .with_context(|| format!("non-numeric value after `{key}`"))
}
