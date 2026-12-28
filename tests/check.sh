set -eu
SDK=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk
[ -d "$SDK" ] || SDK=$(xcrun --show-sdk-path)
mkdir -p build
swiftc -sdk "$SDK" -target arm64-apple-macosx13.0 -module-cache-path /tmp/LPswiftcache src/{Engine,Canvas,Vector,Layout}.swift tests/Artwork.swift -o build/art
build/art
node tests/icon.js
node --check <resources/bridge.jsx
node tests/bridge.test.js
node --check plugin/code.js
node tests/plugin.test.js
swiftc -sdk "$SDK" -target arm64-apple-macosx13.0 -module-cache-path /tmp/LPswiftcache src/{Engine,Canvas,Vector,Layout}.swift tests/Regression.swift -o build/regression
build/regression
swiftc -sdk "$SDK" -target arm64-apple-macosx13.0 -module-cache-path /tmp/LPswiftcache src/{Engine,Canvas,Vector,Layout,Delivery}.swift tests/DeliveryTest.swift -o build/delivery-test
build/delivery-test
swiftc -sdk "$SDK" -target arm64-apple-macosx13.0 -module-cache-path /tmp/LPswiftcache src/{Engine,Canvas,Vector,Layout,Handoff}.swift tests/Versions.swift -o build/version-test
build/version-test
swiftc -sdk "$SDK" -target arm64-apple-macosx13.0 -module-cache-path /tmp/LPswiftcache src/{Engine,Canvas,Vector,Layout,Delivery,Reuse}.swift tests/CanvasTest.swift -o build/canvas-test
build/canvas-test
