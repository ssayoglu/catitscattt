#!/bin/bash
# JPG sprite'ları şeffaf arka planlı PNG'ye dönüştür
# Beyaz ve açık gri arka planı kaldırır

SPRITES_DIR="/Users/serkansayoglu/Documents/antigravity/vibrant-davinci/DesktopCat/Resources/Sprites"

# macOS'un yerleşik sips + Python/CoreImage kullanarak arka plan kaldırma
# Daha basit yaklaşım: ImageMagick varsa kullan, yoksa Python ile yap

if command -v magick &> /dev/null; then
    echo "ImageMagick bulundu, kullanılıyor..."
    for jpg in "$SPRITES_DIR"/cat_*.jpg; do
        base=$(basename "$jpg" .jpg)
        png="$SPRITES_DIR/${base}.png"
        echo "Dönüştürülüyor: $base"
        # Beyaz/açık gri arka planı şeffaf yap (%15 tolerans)
        magick "$jpg" -fuzz 15% -transparent white -trim +repage "$png"
        rm "$jpg"
    done
elif command -v convert &> /dev/null; then
    echo "ImageMagick (legacy) bulundu, kullanılıyor..."
    for jpg in "$SPRITES_DIR"/cat_*.jpg; do
        base=$(basename "$jpg" .jpg)
        png="$SPRITES_DIR/${base}.png"
        echo "Dönüştürülüyor: $base"
        convert "$jpg" -fuzz 15% -transparent white -trim +repage "$png"
        rm "$jpg"
    done
else
    echo "ImageMagick bulunamadı, Python ile dönüştürülüyor..."
    python3 << 'PYEOF'
import os
import sys

sprites_dir = "/Users/serkansayoglu/Documents/antigravity/vibrant-davinci/DesktopCat/Resources/Sprites"

try:
    from PIL import Image
    
    for fname in os.listdir(sprites_dir):
        if fname.endswith('.jpg'):
            base = fname.replace('.jpg', '')
            jpg_path = os.path.join(sprites_dir, fname)
            png_path = os.path.join(sprites_dir, base + '.png')
            
            print(f"Dönüştürülüyor: {base}")
            img = Image.open(jpg_path).convert('RGBA')
            data = img.getdata()
            
            new_data = []
            for item in data:
                # Beyaz ve çok açık renkleri şeffaf yap
                if item[0] > 230 and item[1] > 230 and item[2] > 230:
                    new_data.append((255, 255, 255, 0))
                # Gri checker pattern (transparency grid) tespiti
                elif abs(item[0] - item[1]) < 10 and abs(item[1] - item[2]) < 10 and item[0] > 180:
                    new_data.append((255, 255, 255, 0))
                else:
                    new_data.append(item)
            
            img.putdata(new_data)
            # Trim (crop transparent edges)
            bbox = img.getbbox()
            if bbox:
                img = img.crop(bbox)
            img.save(png_path, 'PNG')
            os.remove(jpg_path)
            print(f"  ✅ {png_path}")
    
    print("Tüm dönüşümler tamamlandı!")
    
except ImportError:
    # Pillow yoksa, CoreImage kullanarak dönüştür
    print("Pillow bulunamadı, sips ile basit dönüşüm yapılıyor...")
    import subprocess
    for fname in os.listdir(sprites_dir):
        if fname.endswith('.jpg'):
            base = fname.replace('.jpg', '')
            jpg_path = os.path.join(sprites_dir, fname)
            png_path = os.path.join(sprites_dir, base + '.png')
            print(f"Dönüştürülüyor: {base}")
            subprocess.run(['sips', '-s', 'format', 'png', jpg_path, '--out', png_path], 
                         capture_output=True)
            os.remove(jpg_path)
            print(f"  ✅ {png_path}")
    print("Not: Arka plan kaldırma yapılamadı (Pillow/ImageMagick gerekli)")
    print("sips ile PNG'ye dönüştürüldü.")
PYEOF
fi

echo ""
echo "Sonuç:"
ls -la "$SPRITES_DIR"
