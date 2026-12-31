# LayerPort · Figma ↔ Illustrator

**Figma 插件 0.9.3 · Mac 0.9.2 预览版** · Apple 芯片 Mac · macOS 13+ · Figma 桌面版 · Adobe Illustrator

[下载 Mac 应用](https://github.com/N1117/figmaAI-format-converter/releases/download/v0.9.3/LayerPort-0.9.2-Mac.zip) · [下载 Figma 插件](https://github.com/N1117/figmaAI-format-converter/releases/download/v0.9.3/LayerPort-Figma-0.9.3.zip) · [版本记录](https://github.com/N1117/figmaAI-format-converter/releases)

1. 首次使用请下载并解压上面两个包，退出旧版后打开 LayerPort.app。应用使用本地临时签名，尚未经过 Apple 公证。
2. 在 Figma 桌面版选择「插件 → 开发 → 从 manifest 导入插件」，选择 **0.9.3 插件包** 中的 `plugin/manifest.json`。Mac 应用内置的是旧版 0.9.2。已安装的用户请看[更新说明](Figma-0.9.3/使用说明.txt)。
3. 选中画框导出，将 .layerport 文件拖入 LayerPort，核对尺寸并生成 AI。若自动接收未响应，可直接手动拖入。
4. 印前请复核文字、标志、二维码、颜色和出血。输出为 RGB。图像差异提示仅供校对。

| 模式 | 用途 |
| --- | --- |
| 分层可编辑 | 在 Illustrator 继续编辑文字和支持的图层 |
| 局部保真 | 将部分矢量和描边转为局部位图，尽量保留普通文字 |
| 高清整图 | 每页嵌入一张 1× 至 4× 的 PNG，页面内文字与图形合并 |

默认本机处理。可选的 ChatGPT 反馈会将诊断框内的文字放入网址，可能直接提交。使用可选的 Codex 修复脚本会处理诊断文本与插件源码副本，可能消耗额度。使用前请检查内容。

## 源码

`Figma-0.9.3/` 是本次独立插件更新，`plugin/` 保留 Mac 0.9.2 内置插件，供桌面编译与旧版测试使用。独立插件可运行 `node Figma-0.9.3/tests/plugin.cjs` 和 `node Figma-0.9.3/tests/ui.cjs` 测试。尚未完成 0.9.3 全流程真机验证。

To build from source, install Xcode Command Line Tools and Node.js. Run `bash tests/check.sh` followed by `bash preview/build.sh` for the 0.9 preview. To build the 0.8.1 interface, run `bash build.sh` and use `build/fixed/LayerPort.app`. Both builds use local ad hoc signatures. The application has not been notarized for external distribution.

## Desktop preview

Run `bash preview/build.sh` to build `build/light/LayerPort.app` independently. The 0.9.2 plugin exports displayed casing and UTF-16 style ranges. The desktop app also recovers missing breaks in older documents where the proof supports the change. Run one edition at a time because both editions accept the same handoff tickets and share user defaults. Normal builds retain the 0.8.1 window.

The preview offers an import screen, a canvas with sizing and type controls, and a zoomable proof of the PDF-compatible saved AI page. The comparison grid uses the source thumbnail resolution. Its pixel difference count does not measure the number of incorrect layers. Details are available from the file info button before generation and the status row afterwards.

## Data handling

- In 高清整图 mode the plugin renders one PNG per frame at 1–4× and keeps its logical dimensions. The Mac uses the full PNG for placement and a separate preview for comparison. A layerport://image/ request can generate an AI alongside a matching new 0.9.2 image-only transfer when automatic reception is enabled and no manual output choices are pending. Only validated, reconstructed bitmap nodes enter that workflow. A manually opened transfer stays in preview until the user generates it.

- The Figma manifest disables network access. Version 1 files remain readable. Version 2 supports multiple pages and a table of shared PNG/JPEG assets. Geometry is relative to each page. The original image is embedded inside a native clip when the fill is supported. Some complex effects retain a raster appearance.
- Each Figma text node produces one point-text story with forced breaks. Mixed ranges use UTF-16 indices mapped to the rendered lines. All new text frames pass a duplicate-edit test before optional outlining. The application reads the saved PDF-compatible AI for proofing and checks every artboard. The reverse direction exports the active artboard.
- The local handoff accepts new, complete .layerport files in the Downloads, Desktop, or configured folder. A layerport://receive/ link carries a single delivery ticket. It cannot specify a path or trigger Illustrator. Cold launch depends on protocol handling by Figma and macOS. The output directory comes from a user-selected input, local receiving directory, or save panel. Files never overwrite a pre-existing export.
- A verified re-export is available in the current session for an unchanged input, per-board size, bleed and outline settings. This uses the saved AI only after checking its digest. Packaging runs again with the current supplier template. Temporary files are cleaned after successful delivery.
- resources/Bleed3.ai is a blank, single-artboard RGB template with native 3 mm bleed. The bridge works on per-job copies. resources/OFL.txt is the SIL Open Font License 1.1. No actual design jobs, personal font files, or vendor converters are distributed here.

## Output sizing and appearance

- CanvasOptions resolves a physical scale for each page. Unit mapping uses one source pixel as the design unit. Linked width and height can apply to a single board or to all matching aspect ratios. The existing 3 mm bleed workflow is a separate, document-wide mode. The Mac verifies the saved trim and bleed boxes for each page.
- Stroke centerlines are computed in Swift from the original fill boundary. The bridge preserves independent fill and stroke opacity, scales dash lengths and reads back the Illustrator bounds, opacity and width. Simple frame strokes are placed outside the content clipping group. Supported PNG/JPEG originals and masks are always retained.
- Mixed text opacity uses local proof colors with a shared frame opacity to keep the original point-text story editable. Recheck against a changed background. Gradients are approximated per character.
- Version 0.8 accepts the existing local delivery tickets for both 0.7 and 0.8 files.
- The 0.8.1 Mac bridge clears stale script objects before creating the output, skips single-line paragraph spacing writes, re-resolves attribute ranges on MRAP and reads back the font, size and fill for each style run. For an Illustrator MRAP error on multi-line spacing it substitutes forced line breaks before styling, preserving all UTF-16 offsets. The bridge checks the full text, including line breaks. Failed objects and document validation failures are counted separately. Automated jobs surface errors in the Mac window, while standalone scripts keep the Illustrator alert.

## Verification

The tests cover text ranges and leading, clip scopes, vector masks, image byte identity and dimensions, missing assets, multi-board file assembly, file handoff, version compatibility, UTF-8 paths and supplier exports. Mocked Figma API tests are separate from the local Illustrator integration tests. Source artwork and workstation-specific integration outputs are excluded.
