# LayerPort · Figma ↔ Illustrator

**0.9 预览版**  ·  2026-12-28  ·  Apple 芯片 Mac  ·  macOS 13+

在 Figma 里选中画框，在 Mac 上确认尺寸和文字状态，即可生成 AI 文件。支持同比例画板批量调整、毫米和厘米换算、可编辑文字或转曲，以及放大校样。

## 使用新版

**[下载 LayerPort 0.9 预览版（Mac ZIP）](https://github.com/N1117/figmaAI-format-converter/releases/download/v0.9.0-preview.1/LayerPort-0.9-Preview-Mac.zip)**　·　[查看安装说明和版本记录](https://github.com/N1117/figmaAI-format-converter/releases/tag/v0.9.0-preview.1)

安装包名为 `LayerPort-0.9-Preview-Mac.zip`，内含应用、Figma 插件与简明说明。

1. 安装 Figma 桌面版和 Adobe Illustrator。退出旧版 LayerPort，解压后打开 LayerPort.app。
2. 首次使用时点击「安装插件」，在 Figma 的「插件 → 开发 → 从 manifest 导入插件」中选取应用定位的 `manifest.json`。已安装 0.8 插件可沿用。
3. 导出画框，在 LayerPort 里确认画板尺寸和文字是否转曲，点击「生成 AI」。交付前核对关键文字、描边、出血和颜色。

此预览版使用本地临时签名，尚未经过 Apple 公证。仓库为私有，发给同事前应确认对方有访问权限，或单独提供 Mac 压缩包。

<details>
<summary>安装包校验值</summary>

SHA-256  `ad627c1cc349f3ab5be54dbe193be049509454f635f26968c9b04e0560f821a7`

</details>

## 源码与版本记录

[浏览 0.9 源码](https://github.com/N1117/figmaAI-format-converter/tree/v0.9.0-preview.1)　·　[查看全部发布版本](https://github.com/N1117/figmaAI-format-converter/releases)

`LayerPort-0.9.bundle.b64` 包含 Git 历史、插件、应用源码、Illustrator 脚本、模板和测试。未附带实际设计稿或个人字体。

| Git 版本 | 说明 |
| --- | --- |
| `v0.9.0-preview.1` | 精简界面、放大校样与结果对照 |
| `v0.8.1` | 原界面，修复 Illustrator 文字写入与失败计数 |
| `v0.7.0`、`v0.6.0` | 历史版本 |

<details>
<summary>恢复并编译 0.9</summary>

选择 Code → Download ZIP，解压，在解压后的目录运行以下命令。编译需要 Xcode 命令行工具，运行测试还需要 Node.js。

```sh
base64 -D -i LayerPort-0.9.bundle.b64 -o LayerPort-0.9.bundle
echo "f4bff1b5e89ef00ab5ba65f199c41a3ac50af8114e376af9a35f877d4785d803  LayerPort-0.9.bundle" | shasum -a 256 -c - && git clone LayerPort-0.9.bundle LayerPort-0.9
cd LayerPort-0.9 && git rev-parse HEAD
```

确认提交为 `7b00165bc0cd24ef391731d9cefcccae6646e35d` 后，在 `LayerPort-0.9` 目录运行 `bash preview/build.sh`。应用位于 `build/light/LayerPort.app`。回归测试可在独立副本中运行 `bash tests/check.sh`。

</details>

<details>
<summary>0.6 原版备份与恢复方法</summary>

**LayerPort 0.6 版本备份** · 2026-12-25 · Apple Silicon / macOS 13+

仓库内的 `LayerPort-0.6.bundle.b64` 包含 Figma 插件、Mac 应用源码、Illustrator 脚本、空白出血模板、测试及使用说明。已排除实际设计稿和字体文件。

### 恢复版本

在仓库页面选择 Code → Download ZIP，解压。在解压后的文件夹内打开终端，运行以下命令。

```sh
base64 -D -i LayerPort-0.6.bundle.b64 -o LayerPort-0.6.bundle
echo "588c8e5792e5354553dbf42763587665d5162473a2c42da617d42fdb28165450  LayerPort-0.6.bundle" | shasum -a 256 -c - && git clone LayerPort-0.6.bundle LayerPort
cd LayerPort
git rev-parse v0.6.0
```

版本应为 `24073dc312d3be44a78b59ab43da554c03c06979`。

### 生成应用

安装 Xcode 命令行工具后，在恢复的 LayerPort 目录执行 `bash build.sh`。应用位于 `build/fixed/LayerPort.app`。在 Figma 桌面端的开发插件菜单选择 `plugin/manifest.json`。回归测试需要 Node.js，运行 `bash tests/check.sh`。

</details>
