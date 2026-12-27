#!/bin/bash
echo "🐱 DesktopCat İndiriliyor ve Kuruluyor..."

# Geçici bir klasör oluştur
TMP_DIR=$(mktemp -d)
cd "$TMP_DIR"

# Repoyu hızlıca klonla (commit SHA bilgisi build.sh için korunur)
echo "📥 GitHub'dan dosyalar çekiliyor..."
git clone --depth 1 https://github.com/ssayoglu/catitscattt.git .

if [ ! -f "build.sh" ]; then
    echo "❌ Hata: GitHub deposuna ulaşılamadı. Lütfen deponun Public (Herkese Açık) olduğundan emin olun."
    exit 1
fi

# Kurulumu çalıştır
echo "🔨 Uygulama derleniyor..."
chmod +x install.sh build.sh
./install.sh

# Geçici klasörü temizle
echo "🧹 Geçici dosyalar temizleniyor..."
cd ~
rm -rf "$TMP_DIR"

echo "✅ Tek kodla kurulum başarıyla tamamlandı!"
