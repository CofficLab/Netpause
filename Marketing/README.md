# 营销素材

## App Store 截图

海报源文件位于 `src/`（静态 HTML/CSS 复刻菜单栏应用界面），`AppStoreScreenshots/render.sh` 用无头 Chrome 将其截图为 App Store 宣传图。macOS 单平台，支持简体中文、繁体中文、日文、英文、西班牙文、德文、法文、葡萄牙文（巴西）、韩文九种语言，每种 4 张：

1. `01-per-app-control` 按应用控制
2. `02-connection-log` 连接记录
3. `03-block-by-default` 默认拦截
4. `04-self-check-repair` 自检与修复

### 输出目录与尺寸

| 目录 | 平台 | 尺寸 | App Store Connect 槽位 |
| --- | --- | --- | --- |
| `mac-<lang>/` | macOS | 2880 × 1800 | Mac |

`<lang>` 为 `hans`、`hant`、`ja`、`en`、`es`、`de`、`fr`、`pt`、`ko` 之一。

页面按 960 × 600 的 CSS 画布排版，渲染时以 3 倍缩放输出 2880 × 1800。所有图片为 8-bit RGB、无 Alpha 通道。输出目录已加入 `.gitignore`，需要时本地渲染。

### 渲染

```sh
cd Marketing/AppStoreScreenshots
./render.sh
```

依赖 Google Chrome。

### 源文件（`src/`）

- `src/hans/mac/` — 简体中文页面
- `src/hant/mac/` — 繁体中文页面
- `src/ja/mac/` — 日文页面
- `src/en/mac/` — 英文页面
- `src/es/mac/` — 西班牙文页面
- `src/de/mac/` — 德文页面
- `src/fr/mac/` — 法文页面
- `src/pt/mac/` — 葡萄牙文（巴西）页面
- `src/ko/mac/` — 韩文页面
- `src/shared/poster.css` — 各语言共用的海报样式
- `src/shared/window.js` — 菜单栏弹出面板的 HTML 模拟器；界面文案按语言存放在 `PACKS`（`zh` / `hant` / `ja` / `en` / `es` / `de` / `fr` / `pt` / `ko`），支持应用列表、连接详情、防火墙告警三种视图
- `src/assets/netpause-icon.png` — 应用图标（品牌行与弹窗标题）
- `src/assets/apps/` — 应用列表里的各应用图标

新增一张海报：在各语言的 `src/<lang>/mac/` 下添加同名 HTML，并把文件名加进 `render.sh` 的 `posters` 数组。

## App Store 元数据

`AppStoreMetadata/` 存放各语言的商店文案（名称、副标题、关键词、宣传文本、描述），九种语言各一份：[zh-Hans.md](AppStoreMetadata/zh-Hans.md)、[zh-Hant.md](AppStoreMetadata/zh-Hant.md)、[ja.md](AppStoreMetadata/ja.md)、[en.md](AppStoreMetadata/en.md)、[es.md](AppStoreMetadata/es.md)、[de.md](AppStoreMetadata/de.md)、[fr.md](AppStoreMetadata/fr.md)、[pt-BR.md](AppStoreMetadata/pt-BR.md)、[ko.md](AppStoreMetadata/ko.md)。
