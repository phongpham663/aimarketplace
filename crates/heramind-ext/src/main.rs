use anyhow::{ensure, Context, Result};
use clap::{Parser, Subcommand};
use std::fs;
use std::io::Write;
use std::path::{Path, PathBuf};
use std::process::Command;
use toml_edit::{DocumentMut, Item, Value};

#[derive(Parser)]
#[command(version, about)]
struct Cli {
    #[command(subcommand)]
    command: Commands,
}

#[derive(Subcommand)]
enum Commands {
    /// Scaffold a basic native extension in the workspace
    New {
        /// Extension ID (lowercase kebab-case, e.g. my-extension)
        id: String,
    },
    /// Build the Cargo crate without packaging or installing
    Build {
        /// Extension directory (default: current directory)
        #[arg(short, long)]
        path: Option<PathBuf>,
        /// Use the Cargo release profile
        #[arg(long)]
        release: bool,
    },
    /// Build a local HeraMind .nep package without installing
    Package {
        /// Extension ID under extensions/ (default: current extension directory)
        id: Option<String>,
        /// Extension directory instead of an ID
        #[arg(short, long, conflicts_with = "id")]
        path: Option<PathBuf>,
    },
    /// Check an extension directory or inspect a .nep package
    Validate {
        /// Extension directory or .nep file (default: current directory)
        #[arg(short, long)]
        path: Option<PathBuf>,
    },
    /// Run the extension's Cargo tests
    Test {
        /// Extension directory (default: current directory)
        #[arg(short, long)]
        path: Option<PathBuf>,
        /// Show captured test output
        #[arg(long, short)]
        verbose: bool,
    },
}

fn main() -> Result<()> {
    let command = Cli::parse().command;
    let cwd = std::env::current_dir()?;

    match command {
        Commands::New { id } => scaffold(workspace_root(&cwd)?, &id),
        Commands::Build { path, release } => {
            let mut cargo = cargo_command("build", path.as_deref().unwrap_or(&cwd))?;
            if release {
                cargo.arg("--release");
            }
            run(&mut cargo)
        }
        Commands::Package { id, path } => package(path.as_deref().unwrap_or(&cwd), id.as_deref()),
        Commands::Validate { path } => validate(&cwd, path.as_deref().unwrap_or(&cwd)),
        Commands::Test { path, verbose } => {
            let mut cargo = cargo_command("test", path.as_deref().unwrap_or(&cwd))?;
            if verbose {
                cargo.args(["--", "--nocapture"]);
            }
            run(&mut cargo)
        }
    }
}

fn scaffold(root: &Path, id: &str) -> Result<()> {
    ensure!(
        id.len() <= 64
            && id.as_bytes().first().is_some_and(u8::is_ascii_lowercase)
            && id.split('-').all(|part| !part.is_empty()
                && part.bytes().all(|b| b.is_ascii_lowercase() || b.is_ascii_digit())),
        "Invalid extension ID '{id}': use lowercase kebab-case starting with a letter (max 64 characters)"
    );
    ensure!(
        id != env!("CARGO_PKG_NAME"),
        "'{id}' is reserved for this CLI"
    );

    let manifest_path = root.join("Cargo.toml");
    let mut workspace = read_manifest(&manifest_path)?;
    let members = workspace
        .get_mut("workspace")
        .and_then(|ws| ws.get_mut("members"))
        .and_then(Item::as_array_mut)
        .context("Workspace Cargo.toml must have a [workspace] members array")?;
    let member = format!("extensions/{id}");
    let add_member = !members.iter().any(|value| value.as_str() == Some(&member));
    if add_member {
        if members.to_string().contains('\n') {
            let mut value = Value::from(member.as_str());
            value.decor_mut().set_prefix("\n    ");
            members.push_formatted(value);
            members.set_trailing_comma(true);
        } else {
            members.push(member.as_str());
        }
    }

    let name = id
        .split('-')
        .map(|part| format!("{}{}", part[..1].to_ascii_uppercase(), &part[1..]))
        .collect::<Vec<_>>()
        .join(" ");
    let description = format!("A HeraMind extension for {name}");
    let lib_suffix = id.replace('-', "_");
    let (version, author, license, extension_type) = ("1.0.0", "Your Name", "MIT", "native");
    let fields = [
        ("{{EXTENSION_ID}}", id),
        ("{{EXTENSION_NAME_UNDERSCORED}}", lib_suffix.as_str()),
        ("{{EXTENSION_DISPLAY_NAME}}", name.as_str()),
        ("{{EXTENSION_DESCRIPTION}}", description.as_str()),
        ("{{EXTENSION_VERSION}}", version),
        ("{{EXTENSION_AUTHOR}}", author),
        ("{{EXTENSION_LICENSE}}", license),
        ("{{EXTENSION_TYPE}}", extension_type),
    ];
    let render = |template: &str| {
        fields
            .iter()
            .fold(template.to_owned(), |text, (key, value)| {
                text.replace(key, value)
            })
    };
    let metadata = serde_json::json!({
        "id": id,
        "name": name,
        "version": version,
        "description": description,
        "author": author,
        "license": license,
        "type": extension_type,
        "categories": ["utility"],
    });

    let path = root.join(&member);
    fs::create_dir(&path).with_context(|| format!("Could not create {}", path.display()))?;
    let result = (|| -> Result<()> {
        fs::create_dir(path.join("src"))?;
        fs::write(
            path.join("Cargo.toml"),
            render(include_str!("../templates/basic/Cargo.toml")),
        )?;
        fs::write(
            path.join("src/lib.rs"),
            render(include_str!("../templates/basic/src/lib.rs")),
        )?;
        fs::write(path.join("metadata.json"), format!("{metadata:#}\n"))?;
        if add_member {
            let mut updated = tempfile::NamedTempFile::new_in(root)?;
            updated
                .as_file()
                .set_permissions(fs::metadata(&manifest_path)?.permissions())?;
            write!(updated, "{workspace}")?;
            updated.persist(&manifest_path)?;
        }
        Ok(())
    })();
    if result.is_err() {
        let _ = fs::remove_dir_all(&path);
    }
    result.with_context(|| format!("Could not scaffold {id}"))?;

    println!("Created {}\nNext: cargo check -p {id}", path.display());
    Ok(())
}

fn package(path: &Path, id: Option<&str>) -> Result<()> {
    let path = path
        .canonicalize()
        .with_context(|| format!("Could not resolve {}", path.display()))?;
    let root = workspace_root(&path)?;
    let extensions = root.join("extensions");
    let id = match id {
        Some(id) => id,
        None => {
            ensure!(
                path.parent() == Some(extensions.as_path()),
                "Pass an extension ID or use --path extensions/<id>"
            );
            path.file_name()
                .and_then(|name| name.to_str())
                .context("Invalid extension directory name")?
        }
    };
    ensure!(
        Path::new(id).file_name().and_then(|name| name.to_str()) == Some(id),
        "Expected an extension ID, not a path: {id}"
    );
    let manifest = read_manifest(&extensions.join(id).join("Cargo.toml"))?;
    ensure!(
        package_name(&manifest)? == id,
        "Extension ID '{id}' must match its Cargo package name"
    );

    run(Command::new("bash")
        .args(["./build.sh", "--single", id])
        .current_dir(root))?;
    println!(
        "Package output: {}",
        root.join("dist/heramind/packages").display()
    );
    Ok(())
}

fn validate(cwd: &Path, path: &Path) -> Result<()> {
    if path.extension().is_some_and(|ext| ext == "nep") {
        let script = workspace_root(cwd)?.join("scripts/test_nep.py");
        return run(Command::new("python3").arg(script).arg(path));
    }

    let mut cargo = cargo_command("check", path)?;
    let metadata = path.join("metadata.json");
    let text = fs::read_to_string(&metadata)
        .with_context(|| format!("Could not read {}", metadata.display()))?;
    let source: serde_json::Value = serde_json::from_str(&text)
        .with_context(|| format!("Invalid JSON in {}", metadata.display()))?;
    ensure!(
        source.is_object(),
        "{} must contain a JSON object",
        metadata.display()
    );
    run(&mut cargo)
}

fn workspace_root(start: &Path) -> Result<&Path> {
    start
        .ancestors()
        .find(|path| {
            path.join("Cargo.toml").is_file()
                && path.join("build.sh").is_file()
                && path.join("extensions").is_dir()
        })
        .with_context(|| {
            format!(
                "Could not find a HeraMind extension workspace from {}",
                start.display()
            )
        })
}

fn read_manifest(path: &Path) -> Result<DocumentMut> {
    let text =
        fs::read_to_string(path).with_context(|| format!("Could not read {}", path.display()))?;
    text.parse()
        .with_context(|| format!("Invalid TOML in {}", path.display()))
}

fn package_name(manifest: &DocumentMut) -> Result<&str> {
    manifest
        .get("package")
        .and_then(|package| package.get("name"))
        .and_then(Item::as_str)
        .context("Expected a Cargo package. Use --path to select an extension directory.")
}

fn cargo_command(subcommand: &str, path: &Path) -> Result<Command> {
    let manifest = read_manifest(&path.join("Cargo.toml"))?;
    let mut command = Command::new("cargo");
    command
        .args([subcommand, "-p", package_name(&manifest)?])
        .current_dir(path);
    Ok(command)
}

fn run(command: &mut Command) -> Result<()> {
    let status = command
        .status()
        .with_context(|| format!("Could not run {command:?}"))?;
    ensure!(status.success(), "{command:?} failed with {status}");
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn scaffolds_a_member_and_matching_source_metadata_without_git() -> Result<()> {
        let checkout = tempfile::tempdir()?;
        let root = checkout.path();
        let extensions = root.join("extensions");
        let workspace = root.join("Cargo.toml");
        fs::create_dir(&extensions)?;
        fs::write(root.join("build.sh"), "")?;
        fs::write(&workspace, concat!(
            "[workspace]\nmembers = [\n    \"extensions/other\",\n    # \"extensions/new-extension\",\n]\n",
            "[workspace.dependencies]\nneomind-extension-sdk = \"=0.8.0\"\n",
        ))?;

        assert_eq!(workspace_root(&extensions)?, root);
        scaffold(root, "new-extension")?;
        let extension = extensions.join("new-extension");
        let cargo = read_manifest(&extension.join("Cargo.toml"))?;
        let metadata: serde_json::Value =
            serde_json::from_slice(&fs::read(extension.join("metadata.json"))?)?;
        let package = &cargo["package"];
        let heramind = &package["metadata"]["heramind"];
        assert_eq!(package_name(&cargo)?, "new-extension");
        assert_eq!(
            cargo["lib"]["name"].as_str(),
            Some("neomind_extension_new_extension")
        );
        assert_eq!(
            cargo["dependencies"]["neomind-extension-sdk"].as_str(),
            Some("=0.8.0")
        );
        assert_eq!(metadata["id"], "new-extension");
        assert_eq!(metadata["name"].as_str(), heramind["name"].as_str());
        assert_eq!(metadata["type"].as_str(), heramind["type"].as_str());
        assert_eq!(metadata["version"].as_str(), package["version"].as_str());
        assert_eq!(
            metadata["author"].as_str(),
            package["authors"]
                .as_array()
                .and_then(|a| a.get(0))
                .and_then(Value::as_str)
        );
        assert_eq!(metadata["license"].as_str(), package["license"].as_str());
        assert_eq!(metadata["categories"], serde_json::json!(["utility"]));
        assert!(metadata.get("builds").is_none());
        assert!(metadata.get("package_url").is_none());

        let workspace_doc = read_manifest(&workspace)?;
        let members = workspace_doc["workspace"]["members"].as_array().unwrap();
        assert_eq!(members.len(), 2);
        assert_eq!(
            members.get(0).and_then(Value::as_str),
            Some("extensions/other")
        );
        assert_eq!(
            members.get(1).and_then(Value::as_str),
            Some("extensions/new-extension")
        );
        assert!(fs::read_to_string(&workspace)?.contains("# \"extensions/new-extension\","));
        assert_eq!(
            workspace_doc["workspace"]["dependencies"]["neomind-extension-sdk"].as_str(),
            Some("=0.8.0")
        );
        assert!(scaffold(root, "new-extension").is_err());
        assert!(scaffold(root, "../unsafe-id").is_err());
        Ok(())
    }
}
