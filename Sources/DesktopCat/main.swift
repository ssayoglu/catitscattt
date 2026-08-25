import AppKit

/// Uygulama giriş noktası.
/// NSApplication'ı .accessory aktivasyon politikası ile başlatır.
/// Bu sayede Dock'ta ve Cmd+Tab listesinde görünmez.

let app = NSApplication.shared

// Agent/Accessory modu: Dock'ta ve Cmd+Tab'da görünmez
app.setActivationPolicy(.accessory)

let delegate = AppDelegate()
app.delegate = delegate

// Ana çalıştırma döngüsünü başlat
app.run()
