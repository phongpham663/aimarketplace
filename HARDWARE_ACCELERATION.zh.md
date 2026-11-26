# HeraMind 扩展硬件加速指南

本指南适用于 `yolo-video`、`yolo-device-inference`、`image-analyzer`、`face-recognition` 等使用 ONNX Runtime (ORT) 的扩展。先看具体扩展的 Cargo 特性、模型和运行时配置，不要把某个扩展的设备选择逻辑当成整个市场的支持矩阵。例如 `paddle-ocr-vl` 是 HTTP 客户端，推理硬件由独立的 PaddleOCR 服务决定。

## 按目标平台检查

| 目标 | 验证事项 |
|---|---|
| macOS | 对启用了 CoreML 的扩展，确认 ORT 与 HeraMind 主机架构匹配。CoreML 可能把部分计算分配给 CPU，日志中的设备名称不代表全程使用 ANE。 |
| Linux | 核对架构、发行版的 glibc 和共享库。CUDA 需要兼容的 NVIDIA 驱动、CUDA/cuDNN 及带 CUDA Execution Provider (EP) 的 ORT。CPU 能否回退由扩展决定。 |
| NVIDIA Jetson | 除 aarch64 外，核对 JetPack/L4T 与 CUDA、cuDNN、ORT provider 的版本和系统库。运行 CPU 版 ORT 的通用 ARM64 包不会因为安装在 Jetson 上就获得 CUDA。DeepStream 还需要匹配的 SDK 和 sidecar。 |
| Windows | 核对 MSVC 运行库和推理 DLL 及其间接依赖；例如 `yolo-video` 的 Windows 默认设备是 CPU。只有在扩展明确支持相应 provider 并在目标系统验证后，才可认定加速可用。 |

## 获取匹配的 ORT

本仓库使用的 `ort` 2.0.0-rc.10 需要 ORT 1.22.x。使用与扩展、目标系统及加速栈匹配的原生库，不要直接采用旧教程的 wheel 版本。参考 [ONNX Runtime CUDA EP 兼容表](https://onnxruntime.ai/docs/execution-providers/CUDA-ExecutionProvider.html)；[Jetson Zoo 的 ONNX Runtime 条目](https://elinux.org/Jetson_Zoo#ONNX_Runtime)是上游资料入口，不是本仓库验收清单。

在 Jetson 上，先检查已安装组件的版本：

```bash
cat /etc/nv_tegra/release
nvcc --version
```

如果使用匹配版本的 Python wheel 检查 provider，下面的命令能显示 wheel 的 provider 和库路径，但不能替代原生扩展测试。进一步确认实际存在 `libonnxruntime.so`（或带版本号的文件）、`libonnxruntime_providers_cuda.so` 和该构建所需的 `libonnxruntime_providers_shared.so`，并用 `ldd` 检查 provider 的依赖是否可解析。

```bash
python3 -c 'import onnxruntime as ort; print(ort.get_available_providers()); print(ort.__file__)'
```

找不到与 JetPack 匹配的 ORT 构建时，需要针对目标环境构建 ORT，或先按 CPU 路径测试，而不是用不同 CUDA ABI 的版本拼装。

## 构建和安装

在 `AIMarketPlace` 根目录执行。制作 `.nep` 需要 Python 3.9+；如果构建前端，建议 Node.js 22。以下是目标为 Linux ARM64 Jetson 时的示例，`ORT_LIB_PATH` 必须改为包含对应原生运行库的真实目录：

```bash
ORT_LIB_PATH=/path/to/matching/onnxruntime/lib ./build.sh --single yolo-video --variant jetson
```

普通 Linux CUDA 构建可使用 `--variant cuda`。这些选项只标记包的硬件变体，不会自动启用 CUDA、选择 Cargo 特性或安装 provider。`ORT_LIB_PATH` 用于查找主 ORT 库；CUDA provider 及其动态依赖不保证由 `build.sh` 一并打包。检查实际 `.nep` 中的文件，并在运行 HeraMind 的环境中安装缺失的库，使 extension runner 能找到它们。运行时具体的 ORT 库路径可由扩展声明的 `ORT_DYLIB_PATH` 提示或服务环境指定；它与打包用的 `ORT_LIB_PATH` 用途不同。

输出位于 `dist/heramind/packages/`，构建不安装。通过 HeraMind 的**扩展 > 上传扩展**选择与目标相符的包，加载模型并运行一次实际推理或推流。必要时按[部署指南](DEPLOYMENT.md)处理模型和外部服务配置。包名、构建成功和模型存在都不能证明加速生效。

## 验证与排错

`yolo-video` 等扩展的 runner 日志会记录设备选择：

```text
[HW] Trying device: Cuda(0)
[HW] Model loaded with device: Cuda(0)
```

`falling back to CPU` 表示已尝试回退，需要追查 provider 或设备初始化失败的原因。`Trying device` 只是请求；即使初始化成功，也应运行固定输入并比较推理时间和硬件使用情况。Jetson 可用 `tegrastats` 观察 GR3D，普通 Linux NVIDIA 主机可用 `nvidia-smi`。

| 症状 | 排查 |
|---|---|
| 缺少 `libonnxruntime_providers_cuda.so` 或 `libcudnn.so` | 确认实际加载的 ORT 版本和 provider 文件；用 `ldd` 查看缺失依赖，并核对目标 CUDA/cuDNN 版本。 |
| `NvRmMemInitNvmap failed: Permission denied` 或 `CUDA failure 999` | 检查运行 HeraMind 的实际服务用户、容器设备映射及设备权限。systemd 可用 `systemctl show -p User -p Group -p SupplementaryGroups <unit>` 检查配置。按本机策略配置所需组，重启服务让新权限生效。不要假定服务名、用户名或组 ID。 |
| 只看到 CPU 或没有设备日志 | 核对模型是否加载、选择的设备、运行时提供器和内存限制；有些扩展在第一次推理时才加载模型。 |
| CUDA 已加载但推理仍慢，日志出现融合算子错误 | 检查 ORT 图优化和 provider 放置。上游 `yolo-video`、`paddle-ocr-v6` 曾对 CUDA 路径使用较低图优化等级，以规避部分融合算子不兼容；不要把该历史修复直接套到其他模型。 |

代码参考：[`yolo-video/src/detector.rs`](extensions/yolo-video/src/detector.rs) 的 `auto_device()`、`with_device_fallback()` 和 `setup_native_lib_paths()`；[`build.sh`](build.sh) 的 ORT 搜索及共享库打包逻辑；各扩展的 `Cargo.toml` 与 `metadata.json`。
