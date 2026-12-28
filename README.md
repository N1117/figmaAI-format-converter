# LayerPort 0.9 预览版 · Figma ↔ Illustrator

Apple Silicon · macOS 13+ · Figma Desktop · Adobe Illustrator

下载安装包后解压并打开 LayerPort.app。已有 Figma 0.8 插件的用户可直接使用。首次使用时，点「安装插件」，在 Figma 桌面版的「插件 → 开发 → 从 manifest 导入插件」中选择应用定位的 manifest.json。详见 [预览版使用说明](preview/使用说明.txt)。

To build from source, install Xcode Command Line Tools and Node.js. Run `bash tests/check.sh` followed by `bash preview/build.sh` for the 0.9 preview. To build the 0.8.1 interface, run `bash build.sh` and use `build/fixed/LayerPort.app`. Both builds use local ad hoc signatures. The application has not been notarized for external distribution.

## Desktop preview

Run `bash preview/build.sh` to build `build/light/LayerPort.app` independently. This 0.9 preview shares the 0.8.1 document model, Illustrator bridge and Figma 0.8 plugin. Run one edition at a time because both editions accept the same handoff tickets and share user defaults. Normal builds retain the 0.8.1 window.

The preview offers an import screen, a canvas with sizing and type controls, and a zoomable proof of the PDF-compatible saved AI page. The comparison grid uses the source thumbnail resolution. Its pixel difference count does not measure the number of incorrect layers. Details are available from the file info button before generation and the status row afterwards.

## Data handling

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
