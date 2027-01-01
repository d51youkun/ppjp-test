#!/bin/bash
set -e
cd "$(dirname "$0")"
APP=SilentCamera
rm -rf build Payload *.ipa
mkdir -p "build/$APP.app/ja.lproj" Payload

SDK=$(xcrun --sdk iphoneos --show-sdk-path)
echo "[*] SDK: $SDK"
xcrun --sdk iphoneos swiftc -parse-as-library -O -whole-module-optimization \
  -sdk "$SDK" -target arm64-apple-ios17.0 \
  -framework SwiftUI -framework AVFoundation -framework Photos \
  -framework ImageIO -framework UniformTypeIdentifiers -framework UIKit \
  -o "build/$APP.app/$APP" \
  "$APP/SilentCameraApp.swift"

cp "$APP/Info.plist" "build/$APP.app/Info.plist"
cp "$APP/ja.lproj/InfoPlist.strings" "build/$APP.app/ja.lproj/"
cp "$APP/ja.lproj/Localizable.strings" "build/$APP.app/ja.lproj/"

# アイコン生成（青グラデーション＋白いレンズ、純Python PNG）
python3 - <<'PY'
import zlib, struct, math
def png(path, size):
    rows = []
    cx = cy = size / 2
    for y in range(size):
        row = bytearray([0])
        for x in range(size):
            t = (x + y) / (2 * size)
            r = int(20 + 40 * t); g = int(90 + 60 * t); b = int(220 - 40 * t)
            d = math.hypot(x - cx, y - cy)
            if d < size * 0.30: r, g, b = 255, 255, 255
            if d < size * 0.22: r, g, b = 15, 40, 90
            if d < size * 0.10: r, g, b = 90, 170, 255
            # 消音マーク（斜線）
            if abs((x - cx) + (y - cy)) < size * 0.035 and d < size * 0.42:
                r, g, b = 255, 70, 70
            row += bytes([r, g, b, 255])
        rows.append(bytes(row))
    raw = b"".join(rows)
    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)
    data = b"\x89PNG\r\n\x1a\n"
    data += chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0))
    data += chunk(b"IDAT", zlib.compress(raw, 9))
    data += chunk(b"IEND", b"")
    open(path, "wb").write(data)
png("build/SilentCamera.app/AppIcon60x60@2x.png", 120)
png("build/SilentCamera.app/AppIcon60x60@3x.png", 180)
png("build/SilentCamera.app/AppIcon76x76@2x.png", 152)
png("icon-512.png", 512)
print("icons ok")
PY

codesign --force --sign - --timestamp=none "build/$APP.app" || true
cp -r "build/$APP.app" "Payload/$APP.app"
zip -9 -r SilentCamera_v1.0.0.ipa Payload >/dev/null
rm -rf Payload build
ls -lh SilentCamera_v1.0.0.ipa
shasum -a 256 SilentCamera_v1.0.0.ipa
