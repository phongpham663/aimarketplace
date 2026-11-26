# HeraMind Marketplace 用户指南

[English Guide](USER_GUIDE.md)

HeraMind 1.3.3 从 `.nep` 包加载原生 ABI 3 扩展。扩展可以提供命令、指标及可选的仪表板组件。请选择与 HeraMind 服务端的操作系统和架构相符的包，而不是按浏览器所在设备选择。

## 安装扩展

**上传扩展包：** 在 HeraMind 中进入**扩展 > 上传扩展**，选择可信的 `.nep`。如果从源码构建，在 `AIMarketPlace` 根目录运行 `./build.sh --single weather-forecast`，包会保存在 `dist/heramind/packages/`，不会自动安装。构建工具和选项见 [SCRIPTS.md](SCRIPTS.md)。

**使用扩展市场：** 进入**扩展 > 扩展市场**，选择有适配服务端平台的包并安装。使用本地市场时，先按[快照说明](SCRIPTS.md#stage-a-snapshot)生成快照。管理员可在**设置 > 偏好设置 > 市场源地址**填写快照根地址，该地址必须能从 HeraMind 服务端访问。未保存市场源时，服务端使用 `HERAMIND_EXTENSION_MARKET_URL` 作为备选设置。

## 可用扩展

下表列出的是[源码项目](extensions/)，不是下载列表或测试通过的包清单。构建前请确认对应项目的依赖。

| 扩展包 ID | 用途 |
|---|---|
| [`weather-forecast`](extensions/weather-forecast/) | 通过 `get_weather` 查询 Open-Meteo 天气，并提供温度、湿度和风速指标。 |
| [`paddle-ocr-vl`](extensions/paddle-ocr-vl/) | 通过独立的 PaddleOCR-VL 服务解析文档；测试实际推理前需配置服务端点。 |
| [`image-analyzer`](extensions/image-analyzer/) | 用 `analyze_image` 运行 YOLOv8 目标检测；需要匹配的模型及推理运行库。 |
| [`yolo-video`](extensions/yolo-video/) | 提供 `start_stream`、`get_stream_stats` 等命令进行 YOLOv11 视频分析；需要模型和原生音视频、推理库。 |

`weather-forecast` 和 `paddle-ocr-vl` 的 2.14.1 包已通过 macOS Apple Silicon 构建验证。这不等同于安装运行验证，也不代表其他平台或后端服务经过验证。

## 使用扩展

1. 在**扩展**页面打开已安装的扩展，检查版本和状态；按需配置服务地址、数据源或模型文件。
2. 在扩展详情页试运行命令。例如通过 `get_weather` 查询 `{"city":"北京"}`。天气扩展需要能访问 Open-Meteo，并提供 `temperature_c`、`humidity_percent` 和 `wind_speed_kmph` 等指标。
3. 如果扩展提供仪表板组件，编辑仪表板并打开**组件市场**，选择对应卡片（如天气预报），配置后保存。开发集成时请参考[带认证的命令接口](EXTENSION_FRONTEND_DESIGN_GUIDE.md#32-calling-heramind-commands)。

## 故障排除

- **扩展市场为空：** 检查已保存的地址是否为快照根地址，服务端能否读取其中的 `main/extensions/index.json`，以及快照是否收录了匹配平台的包。
- **扩展包无法加载：** 检查原生 ABI 是否为 3、系统和架构是否匹配、所需共享库或 DLL 是否齐备。查看 HeraMind 扩展进程的加载日志。
- **卡片缺失或空白：** 确认扩展已安装并运行，`.nep` 内含仪表板组件；查看浏览器控制台和网络请求的加载或命令错误。
- **推理或集成命令失败：** 确认 HeraMind 能访问模型文件或远程服务。ONNX Runtime 和加速器排查见[硬件加速指南](HARDWARE_ACCELERATION.zh.md)。

升级流程见[部署指南](DEPLOYMENT.md)，其他文档、上游来源和许可链接见[文档索引](DOCS.md)。
