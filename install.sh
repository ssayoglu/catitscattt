#!/bin/bash
echo "🐱 DesktopCat Kurulumuna Hoş Geldiniz!"
echo "Uygulama derleniyor..."

# Derleme betiğini çalıştır
bash build.sh

if [ -d "DesktopCat.app" ]; then
    echo "📦 Kuruluyor (/Applications klasörüne taşınıyor)..."
    
    # Eski sürümü kapat
    pkill -f DesktopCat 2>/dev/null
    
    # Uygulamalar klasörüne taşı (varsa eskisini sil)
    rm -rf /Applications/DesktopCat.app
    cp -R DesktopCat.app /Applications/
    
    echo "✅ Kurulum tamamlandı!"
    echo "🚀 Uygulama başlatılıyor..."
    open /Applications/DesktopCat.app
else
    echo "❌ Derleme başarısız oldu. Lütfen build.sh çıktısını kontrol edin."
    exit 1
fi
