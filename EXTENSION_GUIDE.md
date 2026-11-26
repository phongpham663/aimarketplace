# HeraMind Extension Development Guide

Develop native ABI 3 extensions for HeraMind 1.3.3 from the `AIMarketPlace` checkout. The runtime is in the adjacent `../HeraMind` checkout. Extension sources and the compatibility ABI originate with [CamThink/NeoMind](https://github.com/camthink-ai/NeoMind) and [NeoMind-Extensions](https://github.com/camthink-ai/NeoMind-Extensions).

[中文概览](README.zh.md)

---

## Table of Contents

1. [Overview](#overview)
2. [Architecture](#architecture)
3. [Quick Start](#quick-start)
4. [Extension Trait Reference](#extension-trait-reference)
5. [Builder Patterns](#builder-patterns)
6. [Capability System](#capability-system)
7. [Streaming API](#streaming-api)
8. [Helper Macros](#helper-macros)
9. [Error Handling](#error-handling)
10. [Frontend Components](#frontend-components)
11. [Building & Deployment](#building--deployment)
12. [Safety Requirements](#safety-requirements)

---

## Overview

HeraMind loads native Rust `cdylib` extensions from platform-specific `.nep` packages. The workspace pins the published compatibility dependency `neomind-extension-sdk = "=0.8.0"` ([API reference](https://docs.rs/neomind-extension-sdk/0.8.0/neomind_extension_sdk/)). This is not a published HeraMind SDK. Keep the SDK's existing Rust identifiers, such as `neomind_extension_sdk::neomind_export!`: HeraMind 1.3.3 resolves the compatibility symbols.

### Key Features

- **Process Isolation**: The extension runner loads native libraries in a child process to contain extension failures.
- **Native-Only**: One codebase, one runtime model — every extension builds as a native cdylib
- **Runtime Protocol v3**: Stable isolated extension protocol with improved safety
- **Builder Patterns**: Fluent API for defining metrics, commands, and parameters
- **Declarative Macros**: Reduce boilerplate with `neomind_export!`, `metric_float!`, etc.
- **Frontend Components**: React-based dashboard widgets
- **Stream Processing**: Support for real-time data streams (video, sensors, etc.)
- **Capability System**: Fine-grained access control for platform features

### Extension Types

| Type | File Extension | Use Case |
|------|---------------|----------|
| Native | `.dylib` / `.so` / `.dll` | Maximum performance, AI inference |

---

## Architecture

### Process Isolation

The runtime manages extension lifecycle and communicates with the runner via IPC:

```
┌─────────────────────────────────────────────────────────────┐
│                   HeraMind Main Process                      │
│  ┌─────────────────────────────────────────────────────────┐│
│  │             UnifiedExtensionService                      ││
│  │  - IPC communication via stdin/stdout                    ││
│  │  - Manages lifecycle of all extensions                   ││
│  └─────────────────────────────────────────────────────────┘│
└─────────────────────────────────────────────────────────────┘
                               │
                               ▼
┌─────────────────────────────────────────────────────────────┐
│                  Extension Runner Process                    │
│  - Your extension runs here in isolation                    │
│  - Native: loaded via FFI                                   │
│  - Crashes don't affect main process                        │
└─────────────────────────────────────────────────────────────┘
```

### Benefits of Process Isolation

- **Crash Containment**: A runner crash does not directly crash the HeraMind process.
- **Memory Isolation**: Each extension has its own memory space
- **Resource Limits**: CPU and memory can be limited per extension
- **Independent Lifecycle**: Extensions can be restarted without affecting others

### IPC Communication Protocol

The main process communicates with extension processes via JSON messages:

```json
// Execute command
{ "ExecuteCommand": { "command": "analyze", "args": {...}, "request_id": 1 } }

// Get metrics
{ "ProduceMetrics": { "request_id": 2 } }

// Stream processing
{ "InitStreamSession": { "session_id": "xxx", "config": {...} } }
```

---

## Quick Start

### 1. Create an Extension

```bash
cargo run -p heramind-ext -- new my-extension
```

Run this from the workspace root. It creates `extensions/my-extension/` with a Cargo package, source metadata, and a Rust library, then registers it in the workspace. See the [developer CLI](crates/heramind-ext/README.md) for the other commands.

### 2. Configure Cargo.toml

Use the workspace's SDK pin and library naming convention. For example:

```toml
[package]
name = "my-extension"
version = "0.1.0"
edition = "2021"

[lib]
name = "neomind_extension_my_extension"
crate-type = ["cdylib", "rlib"]

[dependencies]
neomind-extension-sdk = { workspace = true }
serde_json = { workspace = true }
tokio = { version = "1", features = ["rt-multi-thread", "sync"] }
```

Keep release profile settings at the workspace root. Use `metadata.json` for the catalog-facing description, categories, author, license, and optional runtime hints. Match its `id` and `version` to the Cargo package and runtime descriptor. Package download URLs and the Marketplace index are generated in the staged snapshot, not authored in `extensions/`.

### 3. Implement Extension (Builder Pattern)

```rust
// src/lib.rs
use neomind_extension_sdk::prelude::*;
use neomind_extension_sdk::ParamBuilder;
use std::any::Any;
use std::sync::atomic::{AtomicI64, Ordering};
use std::sync::OnceLock;

pub struct MyExtension {
    counter: AtomicI64,
}

impl MyExtension {
    pub fn new() -> Self {
        Self {
            counter: AtomicI64::new(0),
        }
    }
}

#[async_trait]
impl Extension for MyExtension {
    fn metadata(&self) -> &ExtensionMetadata {
        static META: OnceLock<ExtensionMetadata> = OnceLock::new();
        META.get_or_init(|| {
            ExtensionMetadata::new(env!("CARGO_PKG_NAME"), "My Extension", env!("CARGO_PKG_VERSION"))
                .with_description("A simple counter")
        })
    }

    fn metrics(&self) -> Vec<MetricDescriptor> {
        vec![
            MetricBuilder::new("counter", "Counter")
                .integer()
                .build(),
        ]
    }

    fn commands(&self) -> Vec<ExtensionCommand> {
        vec![
            CommandBuilder::new("increment")
                .display_name("Increment")
                .description("Increment the counter")
                .param(
                    ParamBuilder::new("amount", MetricDataType::Integer)
                        .display_name("Amount")
                        .description("Amount to add")
                        .default(ParamMetricValue::Integer(1))
                        .build()
                )
                .sample(json!({ "amount": 1 }))
                .build(),
        ]
    }

    async fn execute_command(&self, command: &str, args: &serde_json::Value) -> Result<serde_json::Value> {
        match command {
            "increment" => {
                let amount = args.get("amount")
                    .and_then(|v| v.as_i64())
                    .unwrap_or(1);
                let new_value = self.counter.fetch_add(amount, Ordering::SeqCst) + amount;
                Ok(json!({ "counter": new_value }))
            }
            _ => Err(ExtensionError::CommandNotFound(command.to_string())),
        }
    }

    fn produce_metrics(&self) -> Result<Vec<ExtensionMetricValue>> {
        Ok(vec![
            metric_int!("counter", self.counter.load(Ordering::SeqCst)),
        ])
    }

    fn as_any(&self) -> &dyn Any {
        self
    }
}

// Export FFI - just one line!
neomind_extension_sdk::neomind_export!(MyExtension);
```

### 4. Build and Verify

```bash
./build.sh --single my-extension
```

Upload the `.nep` printed by the build in HeraMind's **Extensions > Upload Extension**. Run the counter command on the extension's details page. No library is installed by the build script.

---

## Extension Trait Reference

### Core Methods

| Method | Returns | Sync/Async | Description |
|--------|---------|------------|-------------|
| `metadata()` | `&ExtensionMetadata` | Sync | Extension identity and version |
| `as_any()` | `&dyn Any` | Sync | Required for SDK downcasting |
| `metrics()` | `Vec<MetricDescriptor>` | Sync | Metric descriptors |
| `commands()` | `Vec<ExtensionCommand>` | Sync | Command descriptors |
| `execute_command()` | `Result<Value>` | **Async** | Execute a named command |
| `produce_metrics()` | `Result<Vec<ExtensionMetricValue>>` | Sync | Produce current metric values |

### Optional Lifecycle Methods

| Method | Default | Description |
|--------|---------|-------------|
| `init(&mut self)` | `Ok(())` | Initialize extension (called once on load) |
| `start(&mut self)` | `Ok(())` | Start extension (after init) |
| `stop(&mut self)` | `Ok(())` | Graceful stop |
| `status(&self)` | `"unknown"` | Current status string |
| `health_check(&self)` | `Ok(true)` | Async health check |
| `configure(&mut self, config)` | `Ok(())` | Apply configuration changes |
| `get_stats(&self)` | `ExtensionStats::default()` | Extension statistics |
| `descriptor(&self)` | `None` | Optional descriptor with commands/metrics |

### Streaming Methods

| Method | Description |
|--------|-------------|
| `stream_capability(&self)` | Return `StreamCapability` if extension supports streaming |
| `latest_output(&self)` | Get latest output for push mode |
| `init_session(&self, session)` | Initialize a streaming session |
| `process_session_chunk(&self, id, chunk)` | Process a chunk in a session |
| `close_session(&self, id)` | Close a streaming session |
| `process_chunk(&self, chunk)` | Process a single chunk (stateless) |

### ExtensionMetadata Builder

```rust
ExtensionMetadata::new("my-extension", "My Extension", "1.0.0")
    .with_description("What it does")
    .with_author("Author Name")
    .with_homepage("https://example.com")
    .with_license("MIT")
    .with_config_parameters(vec![...])
```

### Extension Identity

Give a new package a stable, lowercase, hyphenated ID such as `weather-forecast`. Do not encode the package version or ABI version in a new ID, and do not rename an existing ID. Use that same ID for the directory, Cargo package, descriptor, source metadata, and command target; update the display name separately if needed. Dashboard registry IDs are also immutable for existing components.

---

## Builder Patterns

The SDK provides fluent builder patterns to replace verbose struct construction.

### MetricBuilder

```rust
use neomind_extension_sdk::MetricBuilder;

// Integer metric
MetricBuilder::new("counter", "Counter")
    .integer()
    .unit("count")
    .min(0.0)
    .build()

// Float metric
MetricBuilder::new("temperature", "Temperature")
    .float()
    .unit("°C")
    .min(-40.0)
    .max(85.0)
    .build()

// Boolean metric
MetricBuilder::new("is_active", "Active")
    .boolean()
    .build()

// String metric
MetricBuilder::new("status", "Status")
    .string()
    .build()
```

| Method | Description |
|--------|-------------|
| `.integer()` / `.float()` / `.boolean()` / `.string()` | Set data type |
| `.unit(str)` | Set unit label |
| `.min(f64)` / `.max(f64)` | Set range |
| `.required()` | Mark as required |

### CommandBuilder

```rust
use neomind_extension_sdk::CommandBuilder;

CommandBuilder::new("analyze")
    .display_name("Analyze Image")
    .description("Run image analysis")
    .param(
        ParamBuilder::new("image_data", MetricDataType::String)
            .display_name("Image Data")
            .description("Base64-encoded image")
            .required()
            .build()
    )
    .param(
        ParamBuilder::new("threshold", MetricDataType::Float)
            .display_name("Confidence Threshold")
            .default(ParamMetricValue::Float(0.5))
            .min(0.0)
            .max(1.0)
            .build()
    )
    .sample(json!({ "image_data": "base64...", "threshold": 0.5 }))
    .build()
```

| Method | Description |
|--------|-------------|
| `.display_name(str)` | Human-readable name |
| `.description(str)` | What the command does |
| `.param(ParamDefinition)` | Add a parameter |
| `.param_simple(...)` | Shortcut for simple required parameter |
| `.param_optional(...)` | Shortcut for optional parameter |
| `.param_with_default(...)` | Shortcut with default value |
| `.sample(Value)` | Add example payload |

### ParamBuilder

```rust
use neomind_extension_sdk::ParamBuilder;

ParamBuilder::new("city", MetricDataType::String)
    .display_name("City")
    .description("City name")
    .required()
    .options(vec!["Beijing".into(), "Shanghai".into(), "New York".into()])
    .build()
```

| Method | Description |
|--------|-------------|
| `.display_name(str)` | Human-readable name |
| `.description(str)` | Parameter description |
| `.required()` / `.optional()` | Set requirement |
| `.default(MetricValue)` | Set default value |
| `.min(f64)` / `.max(f64)` | Set range |
| `.options(Vec<String>)` | Set allowed values (dropdown) |

---

## Capability System

Extensions call platform features through the capability bridge. Declare the capabilities an extension needs and handle unavailable capabilities as errors.

### ExtensionCapability Enum

| Capability | Constant | Description |
|-----------|----------|-------------|
| `DeviceMetricsRead` | `device_metrics_read` | Read device metrics |
| `DeviceMetricsWrite` | `device_metrics_write` | Write device metrics (including virtual metrics) |
| `DeviceControl` | `device_control` | Send commands to devices |
| `StorageQuery` | `storage_query` | Query telemetry storage |
| `EventPublish` | `event_publish` | Publish events |
| `EventSubscribe` | `event_subscribe` | Subscribe to events |
| `TelemetryHistory` | `telemetry_history` | Query device telemetry history |
| `MetricsAggregate` | `metrics_aggregate` | Aggregate device metrics |
| `ExtensionCall` | `extension_call` | Call other extensions |
| `AgentTrigger` | `agent_trigger` | Trigger AI agents |
| `RuleTrigger` | `rule_trigger` | Trigger automation rules |
| `DeviceTemplateRegister` | `device_template_register` | Register device type templates |
| `DeviceRegister` | `device_register` | Register device instances |
| `DeviceUnregister` | `device_unregister` | Unregister device instances |
| `Custom(String)` | — | Custom capability |

### Virtual Metrics

Extensions can write virtual metrics for registered devices via the capability bridge. For example:

```rust
use neomind_extension_sdk::prelude::*;

fn report_metric(device_id: &str, value: f64) -> Value {
    CapabilityContext::default().invoke_capability(
        "device_metrics_write",
        &json!({
            "device_id": device_id,
            "metric": "temperature",
            "value": value,
            "is_virtual": true,
        }),
    )
}
```

This call is synchronous and returns a JSON value; handle a failed capability response before reporting success. Keep blocking capability calls off latency-sensitive async paths. If the extension subscribes to device-metric events, avoid feedback loops by ignoring its own virtual output.

---

## Streaming API

Extensions that process real-time data (video, sensors, etc.) can implement streaming.

### StreamCapability

```rust
fn stream_capability(&self) -> Option<StreamCapability> {
    Some(
        StreamCapability::push()
            .with_data_type(StreamDataType::Binary)
            .with_chunk_size(65536, 1048576)
    )
}
```

### Stream Modes

| Mode | Direction | Use Case |
|------|-----------|----------|
| `Stateless` | Any | Single-chunk processing without session |
| `Stateful` | Any | Session-based with `init_session` / `close_session` |
| `Push` | Output | Extension pushes data to client |

### Stream Directions

| Direction | Description |
|-----------|-------------|
| `Upload` | Client sends data to extension |
| `Download` | Extension sends data to client |
| `Bidirectional` | Both directions |

### Stream Data Types

| Type | Description |
|------|-------------|
| `Binary` | Raw binary data |
| `Text` | Text data |
| `Json` | JSON data |

### FlowControl

```rust
FlowControl {
    supports_backpressure: true,
    window_size: 16,
    supports_throttling: false,
    max_rate: 0,
}
```

---

## Helper Macros

### Metric Creation Macros

Replace verbose struct construction with one-liners:

```rust
use neomind_extension_sdk::{metric_float, metric_int, metric_bool, metric_string};

// Each macro auto-fills the timestamp
metric_float!("temperature", 25.5)   // ExtensionMetricValue with Float
metric_int!("counter", 42)           // ExtensionMetricValue with Integer
metric_bool!("is_active", true)      // ExtensionMetricValue with Boolean
metric_string!("status", "ok")       // ExtensionMetricValue with String
```

### Logging Macros

Declare a direct `tracing` dependency to use the logging macros in native code.

```rust
use neomind_extension_sdk::{ext_info, ext_warn, ext_error, ext_debug};

ext_info!("Extension started");
ext_warn!("Low memory: {}MB", mem);
ext_error!("Failed to load model: {}", err);
ext_debug!("Processing chunk {}/{}", i, total);
```

---

## Error Handling

### ExtensionError Variants

| Variant | When to Use |
|---------|-------------|
| `CommandNotFound(name)` | Unknown command name |
| `InvalidArguments(msg)` | Bad or missing parameters |
| `ExecutionFailed(msg)` | General execution failure |
| `NotSupported(msg)` | Feature not supported |
| `Timeout(msg)` | Operation timed out |
| `NotFound(msg)` | Resource not found |
| `InvalidFormat(msg)` | Data format error |
| `InferenceFailed(msg)` | ML model inference failure |
| `SessionNotFound(id)` | Stream session doesn't exist |
| `SessionAlreadyExists(id)` | Duplicate session |
| `InvalidStreamData(msg)` | Bad stream data |
| `LoadFailed(msg)` | Extension loading failure |
| `SecurityError(msg)` | Security violation |
| `ConfigurationError(msg)` | Configuration issue |
| `Io(msg)` | I/O error |
| `Json(msg)` | JSON parse/serialize error |

### Error Propagation Pattern

```rust
async fn execute_command(&self, command: &str, args: &serde_json::Value) -> Result<serde_json::Value> {
    match command {
        "process_data" => {
            let data = args.get("data")
                .and_then(|v| v.as_str())
                .ok_or_else(|| ExtensionError::InvalidArguments("Missing data".into()))?;

            let result = self.process(data)
                .map_err(|e| ExtensionError::ExecutionFailed(format!("Process failed: {}", e)))?;

            Ok(json!({ "result": result }))
        }
        _ => Err(ExtensionError::CommandNotFound(command.to_string())),
    }
}
```

### Panic Safety

```rust
// Recommended: Use ? operator
let value = self.get_value()?;

// Recommended: Use unwrap_or for defaults
let count = args.get("count").and_then(|v| v.as_i64()).unwrap_or(1);

// Avoid: Direct unwrap may cause extension process to exit
let value = some_option.unwrap();
```

---

## Frontend Components

### Project Structure

```
extensions/my-extension/frontend/
├── src/
│   └── index.tsx          # React component
├── package.json           # npm dependencies
├── vite.config.ts         # Vite build config
├── tsconfig.json          # TypeScript config
├── frontend.json          # Component manifest
└── README.md              # Component docs
```

### Component Template

See the [frontend design guide](EXTENSION_FRONTEND_DESIGN_GUIDE.md) for a React component template, HeraMind authentication and command response conventions, and styling rules. Target commands by package ID. Keep the export and its generated dashboard registry ID stable; existing dashboards refer to the registry ID, not the display name.

### Frontend Manifest

```json
{
  "id": "my-extension",
  "version": "1.0.0",
  "entrypoint": "my-extension-components.umd.cjs",
  "components": [
    {
      "name": "MyCard",
      "type": "card",
      "displayName": "My Extension Card",
      "description": "Displays data from my extension",
      "defaultSize": { "width": 300, "height": 200 },
      "refreshable": true,
      "refreshInterval": 5000,
      "hasDataSource": true,
      "dataSourceAllowedTypes": ["device"],
      "configSchema": {
        "mode": {
          "type": "string",
          "title": "Display Mode",
          "enum": ["auto", "dark", "light"],
          "enumTitles": ["Auto", "Dark", "Light"],
          "default": "auto"
        }
      },
      "uiHints": {
        "fieldOrder": ["mode"],
        "visibilityRules": []
      }
    }
  ],
  "dependencies": {
    "react": ">=18.0.0"
  }
}
```

**Config dialog fields:**
- `hasDataSource: true` — Adds Data Source tab for device/data binding
- `dataSourceAllowedTypes` — Filter allowed types: `"device"`, `"device-metric"`, `"extension"`, etc.
- `configSchema` — Auto-generates form fields. Use `enum` + `enumTitles` for dropdowns
- `uiHints.visibilityRules` — Conditional field visibility based on other field values

### Build Frontend

The default package build compiles a declared frontend. To build it separately, use `npm install` and `npm run build` in the extension's `frontend/` directory. Then package from the workspace root; `--skip-frontend` is for reusing a matching bundle already built in `frontend/dist/`.

---

## Building & Deployment

### Build Commands

```bash
cargo test -p my-extension
cargo run -p heramind-ext -- validate --path extensions/my-extension
./build.sh --single my-extension
```

The build writes to `dist/heramind/packages/` without installing. Use `--debug` for an unpackaged debug build and `--skip-package` to skip archive creation. `./build.sh` attempts to build all extensions for the current platform, which needs the native dependencies for those extensions.

### Installation and Marketplace

Upload the `.nep` in HeraMind and verify its commands and dashboard on the target. To distribute through a self-hosted Marketplace, stage explicitly selected `.nep` paths with `./release.sh --base-url <snapshot-root-url> <exact .nep paths>` and serve the snapshot. Staging does not publish or rewrite sources. See [SCRIPTS.md](SCRIPTS.md) for the local server, source URL, and check steps.

---

## Safety Requirements

### Panic Configuration

**Always set `panic = "unwind"` in the workspace root Cargo.toml:**

```toml
[profile.release]
panic = "unwind"  # Allow SDK panic recovery at the native boundary.
opt-level = 3
lto = "thin"
```

### Async Runtime Considerations

| Method | Type | `.await` Allowed? |
|--------|------|-------------------|
| `metadata()` | Sync | No |
| `metrics()` | Sync | No |
| `commands()` | Sync | No |
| `produce_metrics()` | Sync | **No** |
| `execute_command()` | Async | Yes |
| `health_check()` | Async | Yes |
| `configure()` | Async | Yes |

**Pattern:** Cache async results in atomic types for synchronous `produce_metrics()` access.

```rust
pub struct MyExtension {
    last_temperature: AtomicI64,  // Store as fixed-point (temp * 100)
}

// In async command:
self.last_temperature.store((temp * 100.0) as i64, Ordering::SeqCst);

// In produce_metrics (sync):
fn produce_metrics(&self) -> Result<Vec<ExtensionMetricValue>> {
    Ok(vec![
        metric_float!("temperature", self.last_temperature.load(Ordering::SeqCst) as f64 / 100.0),
    ])
}
```

---

## Target Platforms

Each package contains a platform-specific library: `.dylib` on macOS, `.so` on Linux, or `.dll` on Windows. These formats do not imply that every extension has a tested build. Verify architecture and system/shared libraries on Linux, MSVC and dependency DLLs on Windows, and the driver, native libraries, and sidecar versions on accelerator targets. Build and test against the target environment, not just the development machine.

---

## Troubleshooting

### Extension Not Loading

1. Check that `manifest.json` declares native ABI 3 and that the compatibility macro exports the matching ABI.
2. Verify the package matches the target OS and architecture and that its libraries load there.
3. Check HeraMind's extension runner logs for load or IPC errors.

### Extension Process Crashes

1. Check for `unwrap()` or `expect()` calls that may panic
2. Review error handling in command execution
3. Monitor memory usage if processing large data

### Frontend Not Displaying

1. Verify frontend.json exists in extension directory
2. Check component name matches in frontend.json
3. Verify UMD build output exists
4. Check the packaged dashboard registry ID is unique and unchanged from the previous version.

### Performance Issues

1. Check runner logs for timeouts and measure memory and command latency on the target.
2. Consider data chunking for large payloads
3. Cache results in produce_metrics() instead of async operations

---

## Runtime Paths and Features

### Extension Data Directory

HeraMind sets `HERAMIND_EXTENSION_DATA_DIR` to the extension's private writable data directory and `HERAMIND_EXTENSION_DIR` to its installed package directory. Store persistent user state in the data directory, not beside binaries or frontend bundles. The runner also supplies the historical NeoMind equivalents for existing source compatibility.

```rust
let data_dir = std::env::var_os("HERAMIND_EXTENSION_DATA_DIR")
    .map(std::path::PathBuf::from)
    .ok_or_else(|| ExtensionError::ConfigurationError("Missing extension data directory".into()))?;
let config_path = data_dir.join("config.json");
```

### Manifest `env_hints` — runtime env injection

Extensions that need runtime-specific env vars (ORT_DYLIB_PATH for
load-dynamic ONNX Runtime, RKNN/TensorRT lib paths, …) declare them in
`metadata.json`; the runner resolves `{binaries}` / `{extension_dir}`
placeholders and injects at spawn — only when the var is unset AND the
target file exists:

```json
"env_hints": { "ORT_DYLIB_PATH": "{binaries}/{ort_lib}" }
```

`{ort_lib}` is resolved by build.sh per platform (dylib/so/dll). The
platform stays runtime-agnostic; extensions stop shipping bootstrap code.

### Typed events — `neomind_extension_sdk::events`

`SdkEvent::parse(event_type, payload)` accepts both the
`{event_type, payload}` envelope and a bare payload; `DeviceMetricEvent`
carries device_id/metric/value (with `MetricValueData` unwrapping
`{"Float": 1.0}`-style envelopes) and `is_virtual` — skip virtual metrics
to avoid feedback loops with your own `device_metrics_write` output.

### Multimodal chat — `chat::invoke_with_images`

Attach data-URL images to a chat turn; the platform routes them to a
vision-capable backend. Mind the ~1MB capability-input cap — downscale
frames first (≤1024px JPEG is safe).

### Upstream History

The upstream shared vision runtime `vision-common` and its reference consumer `vision-hub` moved to the private NeoMind-Extensions-Pro repository. They are not workspace members or prerequisites for building this checkout's extensions.

## License

See the [repository license](LICENSE) and each extension's declared authors and license. Preserve model and dependency attribution when packaging.
