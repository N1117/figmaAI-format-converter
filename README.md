# figmaAI格式转化

**LayerPort 0.6 版本备份** · 2026-12-25 · Apple Silicon / macOS 13+

仓库内的 `LayerPort-0.6.bundle.b64` 包含 Figma 插件、Mac 应用源码、Illustrator 脚本、空白出血模板、测试及使用说明。已排除实际设计稿和字体文件。

## 恢复版本

在仓库页面选择 Code → Download ZIP，解压。在解压后的文件夹内打开终端，运行以下命令。

```sh
base64 -D -i LayerPort-0.6.bundle.b64 -o LayerPort-0.6.bundle
echo "588c8e5792e5354553dbf42763587665d5162473a2c42da617d42fdb28165450  LayerPort-0.6.bundle" | shasum -a 256 -c - && git clone LayerPort-0.6.bundle LayerPort
cd LayerPort
git rev-parse v0.6.0
```

版本应为 `24073dc312d3be44a78b59ab43da554c03c06979`。

## 生成应用

安装 Xcode 命令行工具后，在恢复的 LayerPort 目录执行 `bash build.sh`。应用位于 `build/fixed/LayerPort.app`。在 Figma 桌面端的开发插件菜单选择 `plugin/manifest.json`。回归测试需要 Node.js，运行 `bash tests/check.sh`。
