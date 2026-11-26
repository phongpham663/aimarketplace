# HeraMind Marketplace 快速开始

在本地检出目录 `AIMarketPlace` 构建原生 ABI 3 的 `.nep`，然后在相邻的 HeraMind 1.3.3 运行时中安装。构建不依赖 `../HeraMind` 源码，也不会改动它。

## 1. 构建一个扩展

在仓库根目录使用 Bash、[锁定的 Rust 工具链](rust-toolchain.toml)和 `jq`。生成 `.nep` 或市场快照需要 Python 3.9+；仅使用 `--debug` 或 `--skip-package` 编译时不需要 Python。构建前端和运行本地 `make check` 建议使用 Node.js 22（与 CI 相同）和 npm。硬件相关扩展还需要目标平台的库、驱动或配套服务。

```bash
./build.sh --single weather-forecast
```

输出在 `dist/heramind/packages/`，不会自动安装。使用实际构建输出的文件名。`weather-forecast` 和 `paddle-ocr-vl` 的 2.14.1 包已在 macOS Apple Silicon 上完成构建验证；这不是其他平台、推理服务或运行环境的兼容性结论。

## 2. 上传并验证

在 HeraMind 中打开**扩展 > 上传扩展**，选择与服务端操作系统和架构相符的 `.nep`。从扩展详情运行 `get_weather`（例如 `{"city":"北京"}`），再从仪表板组件市场添加天气卡片。

`.nep` 是 ZIP 归档，根目录 `manifest.json` 声明 `heramind-extension-package`、ABI 3、扩展 ID、版本和平台。原生库位于 `binaries/<platform>/`；可选的前端和模型分别位于 `frontend/` 和 `models/`。可先检查包结构，例如：

```bash
cargo run -p heramind-ext -- validate --path dist/heramind/packages/weather-forecast-2.14.1-darwin_aarch64.nep
```

上面是 Apple Silicon 的示例文件名；结构验证不能替代实际加载和命令测试。

## 3. 可选：生成本地市场快照

按[脚本说明](SCRIPTS.md#stage-a-snapshot)将确切的 `.nep` 路径传给 `release.sh` 并提供 `--base-url`。脚本在 `dist/heramind/market/` 下生成快照，不发布、不安装，也不修改源码。启动本地 HTTP 服务后，在 HeraMind 的**设置 > 偏好设置 > 市场源地址**填写可从运行时访问的快照根地址。未保存市场源时，也可在服务端设置 `HERAMIND_EXTENSION_MARKET_URL`。

更多说明：[用户指南](USER_GUIDE.zh.md)、[扩展开发](EXTENSION_GUIDE.zh.md)、[部署与更新](DEPLOYMENT.md)、[硬件加速](HARDWARE_ACCELERATION.zh.md)。
