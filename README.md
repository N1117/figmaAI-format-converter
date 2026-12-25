# LayerPort 0.6

Local Apple Silicon utility for macOS 13+, Figma Desktop and Illustrator. Build on a Mac with Xcode Command Line Tools and Node.js.

- Run bash tests/check.sh from the repository root. Tests cover line recovery, nested groups, gradient runs, the exchange reader, print geometry, the blank AI template, UTF-8 ZIP names, packaging, safe paths, and template persistence in an isolated defaults suite.
- Run bash build.sh. The resulting ad hoc signed app is build/fixed/LayerPort.app. Register plugin/manifest.json with Figma. See 使用说明.txt for installation and limitations.
- src/Delivery.swift stores drafts and named templates in macOS UserDefaults. The user chooses the output directory. Incoming JSON cannot provide output URLs. Jobs use isolated temporary directories and clean up after successful delivery.
- resources/Bleed3.ai is an empty, single-artboard Illustrator 2025 RGB seed with 3 mm native bleed on all sides. It contains no customer artwork. The bridge works on per-job copies. The app checks the saved TrimBox and BleedBox.
- resources/OFL.txt is the unmodified SIL Open Font License 1.1. The supplier export adds the local fonts' copyright notices. No fonts, actual user designs, or vendor conversion software are distributed in this source archive.
- Manual integration tests used Illustrator 2025 on macOS. Press proofs use a maximum channel difference above 8. The comparison includes font rendering and antialiasing. Always review prepress choices with the printer.
