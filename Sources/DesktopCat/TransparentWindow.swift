import AppKit

/// Saydam, çerçevesiz, gölgesiz pencere alt sınıfı.
/// Arka planı tamamen şeffaftır ve sadece içerik (kedi) görünür.
final class TransparentWindow: NSWindow {
    
    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless],      // Çerçevesiz pencere
            backing: .buffered,
            defer: false
        )
        
        // Pencere seviyesi: her zaman üstte
        level = .floating
        
        // Şeffaflık ayarları
        backgroundColor = .clear          // Arka plan tamamen saydam
        isOpaque = false                   // Opak değil
        hasShadow = false                  // Gölge yok
        
        // Pencere davranışı
        isReleasedWhenClosed = false
        ignoresMouseEvents = false         // Mouse olaylarını yakala
        
        // Tam ekran / Spaces ile uyumluluk
        collectionBehavior = [
            .canJoinAllSpaces,             // Tüm masaüstlerinde görünsün
            .stationary,                    // Alanlar arası geçişte sabit kalsın
            .fullScreenAuxiliary           // Tam ekran uygulamalarda bile görünsün
        ]
        
        // Saydam içerik
        isMovable = false                  // Manuel sürükleme yapacağız
    }
    
    // Pencere key window olabilsin (mouse olayları için gerekli)
    override var canBecomeKey: Bool { true }
    
    // Ana pencere olamaz (agent app olduğu için)
    override var canBecomeMain: Bool { false }
}
