# HeraMind 扩展开发指南

[English Guide](EXTENSION_GUIDE.md)

在 `AIMarketPlace` 中开发扩展，在相邻的 `../HeraMind` 运行时中验证。HeraMind 1.3.3 加载原生 ABI 3 的 `.nep`，并通过独立的 extension runner 进程执行原生库。扩展与兼容 ABI 源自 [CamThink/NeoMind](https://github.com/camthink-ai/NeoMind) 和 [NeoMind-Extensions](https://github.com/camthink-ai/NeoMind-Extensions)。

工作区使用已发布的兼容依赖 `neomind-extension-sdk = "=0.8.0"`（[API 参考](https://docs.rs/neomind-extension-sdk/0.8.0/neomind_extension_sdk/)），不是已发布的 HeraMind SDK。保留 `neomind_extension_sdk::neomind_export!` 等兼容标识，运行时支持这些导出符号。

## 快速开始

在 `AIMarketPlace` 根目录运行：

```bash
cargo run -p heramind-ext -- new my-extension
cargo test -p my-extension
./build.sh --single my-extension
```

CLI 创建 `extensions/my-extension/` 并注册 Cargo workspace 成员；详见 [开发 CLI](crates/heramind-ext/README.md)。生成的 `Cargo.toml`、`metadata.json` 和 `src/lib.rs` 分别描述依赖、目录元数据和运行行为。Cargo 库应为 `cdylib`；工作区中的包可以用 `neomind-extension-sdk = { workspace = true }` 继承固定版本。

新扩展使用小写、连字符分隔且不含版本的包 ID。目录、Cargo 包、运行时描述符和 `metadata.json` 使用相同 ID；包版本也需保持一致。可修改显示名称，不要改已有扩展包 ID 或仪表板注册 ID。源码分类放在 `metadata.json` 的 `categories`，保留作者、许可证、引用和真实的模型来源地址；不要在源码中维护扩展下载 URL 或市场索引。

## Extension Trait 参考

实现在 `src/lib.rs`。先使用 CLI 生成的 `ping` 验证流程，再参考[英文指南中的计数器示例](EXTENSION_GUIDE.md#3-implement-extension-builder-pattern)增加指标、命令和参数。

| 方法 | 作用 |
|---|---|
| `metadata()` / `as_any()` | 必需：提供扩展身份和版本，以及 SDK 的类型转换。可用 `OnceLock` 缓存元数据。 |
| `metrics()` / `commands()` | 同步返回指标或命令描述的 `Vec`。 |
| `execute_command()` | 异步执行命令，返回 JSON 或 `ExtensionError`。 |
| `produce_metrics()` | 同步返回当前指标；可读取已缓存的结果，不在此处 `.await`。 |
| `init()` / `start()` / `stop()` | 可选的同步生命周期方法。 |
| `health_check()` / `configure()` | 可选的异步方法，用于健康检查和配置更新。 |

### 构建器模式

使用 `MetricBuilder` 和 `CommandBuilder` 声明指标与命令，用 `ParamBuilder` 设置参数类型、默认值及可选值。比如天气扩展可这样声明必填的城市参数：

```rust
use neomind_extension_sdk::{MetricDataType, ParamBuilder};

let city = ParamBuilder::new("city", MetricDataType::String)
    .display_name("城市")
    .description("城市名称")
    .required()
    .build();
```

`metric_int!` 和 `metric_float!` 等宏可生成带时间戳的值。Native 代码使用 SDK 日志宏时需声明 `tracing` 依赖。入口由 `neomind_extension_sdk::neomind_export!` 生成，不要自行替换 ABI 符号。

### 能力系统与流式 API

通过能力桥读取或写入设备指标、订阅事件或调用其他扩展。仅声明需要的能力，并处理调用失败。处理设备指标事件时，可以用 `neomind_extension_sdk::events::SdkEvent::parse` 解析，并根据 `is_virtual` 忽略自身产生的虚拟指标，避免循环。

实时数据可通过 `stream_capability()` 声明流模式和数据类型。有状态流实现会话初始化、分块处理和关闭；推送模式可实现 `latest_output()`。不要把视频或其他大负载塞入同步指标。能力请求和命令载荷有大小限制；采用分块或缩小输入。详细签名以固定版本的 SDK 为准。

### 错误处理与安全要求

- 用 `ExtensionError::InvalidArguments` 报告错误输入，用 `CommandNotFound` 报告未知命令；避免对用户输入直接调用 `unwrap()`。
- 在 workspace 根 `Cargo.toml` 保留 `panic = "unwind"`，让 SDK 有机会捕获越过原生边界前的 panic。进程隔离用于限制故障影响，不等于无需处理错误。
- 把阻塞 I/O 或长计算移出异步执行器，例如使用 `spawn_blocking`；在 `produce_metrics()` 中读取缓存。

## 前端组件

可选的 `frontend/` 下用 `frontend.json` 声明 `entrypoint` 和组件导出。例如 `name: "MyCard"` 对应同名导出，`type: "card"` 表示类别，而包内清单生成的组件 `type` 是已有仪表板绑定使用的注册 ID。修改组件列表后比较新旧清单，不能更改已有注册 ID。

使用 `forwardRef`、作用域 CSS 和 HeraMind 主题变量，输出 UMD 并将 React、ReactDOM 和 JSX 运行时设为外部依赖。可用 `configSchema` 生成配置表单，`hasDataSource` 与 `dataSourceAllowedTypes` 声明可用的数据源。示例见[前端设计指南](EXTENSION_FRONTEND_DESIGN_GUIDE.md)；Node.js 22 与 CI 一致。

命令以扩展包 ID 为目标。直接调用 `/api/extensions/{id}/command` 时使用 HeraMind 的认证方式：浏览器令牌键为 `heramind_token`（本地存储）和 `heramind_token_session`（会话存储）；原始 HTTP 响应的命令结果是 `data.result`，不是整个 `data`。

## 构建与部署

- `make check` 运行本地目录生成、前端适配和 Rust 检查。`./build.sh --single my-extension --debug` 或 `--skip-package` 仅构建，不需要 Python。
- `./build.sh --single my-extension` 默认在 `dist/heramind/packages/` 输出 `.nep`，不会自动安装。创建包和生成市场快照都需要 Python 3.9+；`--skip-frontend` 只在已有匹配的 `frontend/dist/` 或无前端时使用。
- 在 HeraMind 的**扩展 > 上传扩展**中安装并验证加载、命令与组件。如果需要本地市场，用 `release.sh --base-url <快照根地址> <确切的 .nep 路径>` 生成快照；不会发布或修改源码。完整流程见[脚本说明](SCRIPTS.md)和[部署指南](DEPLOYMENT.md)。
- `./build.sh` 尝试构建所有源码。不要用源码存在或打包成功推断平台兼容：Linux 需验证共享库，Windows 需验证 MSVC 和依赖 DLL；CUDA、Jetson 等还需核对驱动、原生库和配套进程，见[硬件加速指南](HARDWARE_ACCELERATION.zh.md)。

## 运行时路径

- `HERAMIND_EXTENSION_DIR` 指向安装目录；`HERAMIND_EXTENSION_DATA_DIR` 指向扩展专用的持久化目录。不要将用户配置、授权或模型缓存存到会被替换的包文件旁边。旧 NeoMind 环境变量仍作为已有源码的兼容别名。
- 可在源码 `metadata.json` 的 `env_hints` 声明运行时库路径。运行时可解析 `{binaries}` 和 `{extension_dir}`，在变量未设置且目标存在时注入。例如 `"ORT_DYLIB_PATH": "{binaries}/{ort_lib}"`。这不替代在目标系统验证库版本和依赖。
- 排查加载问题先核对包的 ABI、目标平台及运行时日志。组件缺失时核对 UMD entrypoint、导出名称及包内注册 ID。

## 上游历史与许可

上游共享视觉运行时 `vision-common` 和示例 `vision-hub` 已迁至私有的 **NeoMind-Extensions-Pro**；它们不属于本 workspace，也不是本仓库构建前提。仓库许可见 [LICENSE](LICENSE)；各扩展、模型和依赖保留原有作者、许可和引用。
