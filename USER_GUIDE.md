# HeraMind Marketplace User Guide

[中文指南](USER_GUIDE.zh.md)

HeraMind 1.3.3 loads native ABI 3 extensions from `.nep` packages. Extensions can expose commands, metrics, and optional dashboard components. Use a package built for the HeraMind server's operating system and architecture, not just the machine running your browser.

## Installing Extensions

**Upload a package:** In HeraMind, go to **Extensions > Upload Extension** and select a trusted `.nep`. If you are building from source, `./build.sh --single weather-forecast` from `AIMarketPlace` creates a package under `dist/heramind/packages/` without installing it. See [SCRIPTS.md](SCRIPTS.md) for the tools and build options.

**Use a Marketplace:** Navigate to **Extensions > Marketplace**, select an extension with a package for your server, and install it. To try a local catalog, follow the [staging guide](SCRIPTS.md#stage-a-snapshot). An admin can set **Settings > Preferences > Marketplace source URL** to the served snapshot root, which must be reachable by the HeraMind server. `HERAMIND_EXTENSION_MARKET_URL` is the server fallback when no source is saved.

## Available Extensions

These are [source projects](extensions/), not a list of downloadable or tested packages. Read each extension's prerequisites before building.

| Package ID | What it does |
|---|---|
| [`weather-forecast`](extensions/weather-forecast/) | Gets weather from Open-Meteo with `get_weather` and reports temperature, humidity, and wind metrics. |
| [`paddle-ocr-vl`](extensions/paddle-ocr-vl/) | Parses documents via a separate PaddleOCR-VL service. Configure the service endpoint before testing real inference. |
| [`image-analyzer`](extensions/image-analyzer/) | Detects objects with YOLOv8 via `analyze_image`; needs a compatible model and inference runtime. |
| [`yolo-video`](extensions/yolo-video/) | Runs YOLOv11 video analysis, with commands such as `start_stream` and `get_stream_stats`; needs models and native video/inference libraries. |

`weather-forecast` and `paddle-ocr-vl` 2.14.1 have verified macOS Apple Silicon builds. A verified build is not an installation test or a claim that other platforms or backend services work.

## Using Extensions

1. In **Extensions**, open the installed extension and check its version and status. Configure any required endpoints, data sources, or model files.
2. Try a command on the extension's details page. For Weather Forecast, call `get_weather` with a city, such as `{"city":"Beijing"}`. The extension needs access to Open-Meteo. It exposes metrics such as `temperature_c`, `humidity_percent`, and `wind_speed_kmph`.
3. For an extension with a dashboard component, edit a dashboard and open the **Component Marketplace**. Select its card, such as **Weather Forecast**, configure it, and save the dashboard. If building an integration rather than using the UI, see the [authenticated command contract](EXTENSION_FRONTEND_DESIGN_GUIDE.md#32-calling-heramind-commands).

## Troubleshooting

- **Marketplace is empty:** Verify the saved source URL is the snapshot root and the server can fetch `main/extensions/index.json` under it. Check that the chosen package was staged for the runtime's platform.
- **Package will not load:** Confirm native ABI 3, the correct OS and architecture, and matching shared libraries or DLLs. Check the HeraMind runner logs for missing libraries and load errors.
- **Card is missing or blank:** Check the extension is installed and running, that its `.nep` includes a dashboard component, and that the browser console and network panel show no load or command errors.
- **An inference or integration command fails:** Verify that the required models or remote service are accessible to HeraMind. See the [hardware guide](HARDWARE_ACCELERATION.zh.md) for ONNX Runtime and accelerator checks.

See [Deployment](DEPLOYMENT.md) for upgrades and [DOCS.md](DOCS.md) for the full index, upstream attribution, and licensing references.
