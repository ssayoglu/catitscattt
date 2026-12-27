#!/bin/bash

# DesktopCat Build Script v2
# Sprite tabanlı macOS Masaüstü Sanal Kedi Uygulaması
# Kaynak dosyaları derler, sprite'ları ekler ve .app bundle oluşturur.

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUILD_DIR="${SCRIPT_DIR}/.build"
APP_NAME="DesktopCat"
APP_BUNDLE="${SCRIPT_DIR}/${APP_NAME}.app"
SOURCES_DIR="${SCRIPT_DIR}/Sources/DesktopCat"
RESOURCES_DIR="${SCRIPT_DIR}/Resources"

echo "🐱 DesktopCat v2 Derleniyor..."
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

# Swift derleyici kontrolü
if ! command -v swiftc &> /dev/null; then
    echo "❌ Hata: swiftc bulunamadı. Xcode Command Line Tools yüklü olmalı."
    echo "   Yüklemek için: xcode-select --install"
    exit 1
fi

# Temizlik
echo "🧹 Temizleniyor..."
rm -rf "${APP_BUNDLE}"
mkdir -p "${BUILD_DIR}"

# Kaynak dosyaları topla
SWIFT_FILES=$(find "${SOURCES_DIR}" -name "*.swift" | sort)
echo "📝 Kaynak dosyalar:"
for f in ${SWIFT_FILES}; do
    echo "   $(basename "$f")"
done

# Sprite dosyalarını kontrol et
echo ""
echo "🎨 Sprite dosyaları:"
SPRITE_COUNT=$(ls -1 "${RESOURCES_DIR}/Sprites/"*.png 2>/dev/null | wc -l | tr -d ' ')
echo "   ${SPRITE_COUNT} sprite bulundu"
ls -1 "${RESOURCES_DIR}/Sprites/"*.png 2>/dev/null | while read f; do
    echo "   🖼️  $(basename "$f")"
done

# Derle
echo ""
echo "🔨 Derleniyor..."
xcrun swiftc \
    -o "${BUILD_DIR}/${APP_NAME}" \
    -sdk "$(xcrun --show-sdk-path)" \
    -target "$(uname -m)-apple-macosx13.0" \
    -framework AppKit \
    -framework SwiftUI \
    -framework Combine \
    -O \
    ${SWIFT_FILES}

echo "✅ Derleme başarılı!"

# .app bundle oluştur
echo ""
echo "📦 App bundle oluşturuluyor..."
mkdir -p "${APP_BUNDLE}/Contents/MacOS"
mkdir -p "${APP_BUNDLE}/Contents/Resources/Sprites"

# Binary kopyala
cp "${BUILD_DIR}/${APP_NAME}" "${APP_BUNDLE}/Contents/MacOS/${APP_NAME}"

# Info.plist kopyala ve mevcut Git commit bilgisini göm (otomatik güncelleme için)
cp "${RESOURCES_DIR}/Info.plist" "${APP_BUNDLE}/Contents/Info.plist"
COMMIT_SHA=$(git -C "${SCRIPT_DIR}" rev-parse HEAD 2>/dev/null || echo "")
COMMIT_DATE=$(git -C "${SCRIPT_DIR}" log -1 --format=%cI 2>/dev/null || echo "")
if [ -n "${COMMIT_SHA}" ]; then
    /usr/libexec/PlistBuddy -c "Delete :DesktopCatCommitSHA" "${APP_BUNDLE}/Contents/Info.plist" 2>/dev/null || true
    /usr/libexec/PlistBuddy -c "Add :DesktopCatCommitSHA string ${COMMIT_SHA}" "${APP_BUNDLE}/Contents/Info.plist"
    echo "🔖 Commit SHA gömüldü: ${COMMIT_SHA:0:7}"
fi
if [ -n "${COMMIT_DATE}" ]; then
    /usr/libexec/PlistBuddy -c "Delete :DesktopCatCommitDate" "${APP_BUNDLE}/Contents/Info.plist" 2>/dev/null || true
    /usr/libexec/PlistBuddy -c "Add :DesktopCatCommitDate string ${COMMIT_DATE}" "${APP_BUNDLE}/Contents/Info.plist"
fi

# Sprite'ları kopyala
echo "🎨 Sprite'lar kopyalanıyor..."
cp "${RESOURCES_DIR}/Sprites/"*.png "${APP_BUNDLE}/Contents/Resources/Sprites/" 2>/dev/null || true

# PkgInfo oluştur
echo -n "APPL????" > "${APP_BUNDLE}/Contents/PkgInfo"

# Ad-hoc imzalama
echo "🔐 İmzalanıyor..."
codesign --force --sign - "${APP_BUNDLE}" 2>/dev/null || true

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "✅ Build tamamlandı!"
echo "📍 Konum: ${APP_BUNDLE}"
echo ""
echo "📊 Bundle içeriği:"
echo "   Binary: $(du -h "${APP_BUNDLE}/Contents/MacOS/${APP_NAME}" | cut -f1)"
echo "   Sprites: $(du -sh "${APP_BUNDLE}/Contents/Resources/Sprites" | cut -f1)"
echo "   Toplam: $(du -sh "${APP_BUNDLE}" | cut -f1)"
echo ""
echo "🚀 Çalıştırmak için:"
echo "   open ${APP_BUNDLE}"
echo ""
echo "🛑 Kapatmak için:"
echo "   Menü çubuğundaki 🐱 ikonundan 'Çıkış' seçin"
echo "   veya: pkill -f DesktopCat"
