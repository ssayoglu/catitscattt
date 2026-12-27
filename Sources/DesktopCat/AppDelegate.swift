import AppKit
import SwiftUI
import ServiceManagement

/// Uygulama delegesi. Saydam pencere oluşturur, SwiftUI view'ı barındırır.
final class AppDelegate: NSObject, NSApplicationDelegate {
    
    private var window: TransparentWindow!
    private var statusItem: NSStatusItem!
    private let viewModel = CatViewModel()
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        setupStatusBarMenu()
        setupWindow()
        
        // Uygulama açılışında ve her 30 dakikada bir arka planda otomatik güncelleme kontrolü yap
        AutoUpdater.shared.startPeriodicChecks()
    }
    
    // MARK: - Status Bar Menu
    
    private func setupStatusBarMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "cat.fill", accessibilityDescription: "Desktop Cat")
            if button.image == nil { button.title = "🐱" }
        }
        
        let menu = NSMenu()
        
        let titleItem = NSMenuItem(title: "🐱 Masaüstü Kedi \(AutoUpdater.shared.shortVersionLabel)", action: nil, keyEquivalent: "")
        titleItem.isEnabled = false
        menu.addItem(titleItem)
        menu.addItem(NSMenuItem.separator())
        
        menu.addItem(NSMenuItem(title: "Kediyi Uyandır", action: #selector(wakeCat), keyEquivalent: "w"))
        menu.addItem(NSMenuItem(title: "Kediyi Yürüt", action: #selector(walkCat), keyEquivalent: "k"))
        menu.addItem(NSMenuItem(title: "Ekranı Tırmalat", action: #selector(scratchScreen), keyEquivalent: "t"))
        menu.addItem(NSMenuItem(title: "Konumu Sıfırla", action: #selector(resetPosition), keyEquivalent: "r"))
        
        menu.addItem(NSMenuItem.separator())
        
        let wanderItem = NSMenuItem(title: "Masaüstünde Gezin (Yürüme)", action: #selector(toggleWandering), keyEquivalent: "")
        wanderItem.state = viewModel.isWanderingEnabled ? .on : .off
        menu.addItem(wanderItem)
        
        menu.addItem(NSMenuItem.separator())
        
        // Otomatik Güncelleme
        let autoUpdateItem = NSMenuItem(title: "Otomatik Güncelleme", action: #selector(toggleAutoUpdate), keyEquivalent: "")
        autoUpdateItem.state = AutoUpdater.shared.isAutoUpdateEnabled ? .on : .off
        menu.addItem(autoUpdateItem)
        
        // Güncelleme Kontrolü
        menu.addItem(NSMenuItem(title: "Şimdi Güncellemeleri Kontrol Et...", action: #selector(checkUpdates), keyEquivalent: ""))
        
        // Açılışta Başlat (Launch at Login)
        let launchItem = NSMenuItem(title: "Bilgisayar Açılışında Başlat", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        launchItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(launchItem)
        
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Çıkış", action: #selector(quitApp), keyEquivalent: "q"))
        
        statusItem.menu = menu
    }
    
    // MARK: - Window Setup
    
    private func setupWindow() {
        let windowSize = NSSize(width: 220, height: 350)
        let screenFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let startX = screenFrame.maxX - windowSize.width - 50
        let startY = screenFrame.minY + 60
        
        let contentRect = NSRect(x: startX, y: startY, width: windowSize.width, height: windowSize.height)
        window = TransparentWindow(contentRect: contentRect)
        
        let catView = CatView(viewModel: viewModel)
        let hostingView = DraggableHostingView(rootView: catView)
        hostingView.frame = NSRect(origin: .zero, size: windowSize)
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor
        
        hostingView.onTap = { [weak self] in self?.viewModel.onTap() }
        hostingView.onDragStart = { [weak self] in self?.viewModel.onDragStart() }
        hostingView.onDragEnd = { [weak self] in self?.viewModel.onDragEnd() }
        hostingView.onHoverEnter = { [weak self] in self?.viewModel.onHoverEnter() }
        hostingView.onHoverExit = { [weak self] in self?.viewModel.onHoverExit() }
        hostingView.onDragPositionUpdate = { [weak self] dx in self?.viewModel.onDragPositionUpdate(deltaX: dx) }
        
        window.contentView = hostingView
        window.orderFrontRegardless()
        
        // Masaüstünde yürüme için pencere koordinat köprülerini bağla
        viewModel.getWindowFrame = { [weak self] in
            self?.window.frame ?? .zero
        }
        viewModel.getScreenVisibleFrame = { [weak self] in
            self?.window.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        }
        viewModel.moveWindowOrigin = { [weak self] origin in
            self?.window.setFrameOrigin(origin)
        }
    }
    
    // MARK: - Menu Actions
    
    @objc private func wakeCat() { viewModel.onTap() }
    
    @objc private func walkCat() { viewModel.triggerWalkNow() }
    
    @objc private func scratchScreen() { viewModel.triggerScreenScratch(isManual: true) }
    
    @objc private func toggleWandering(_ sender: NSMenuItem) {
        viewModel.isWanderingEnabled.toggle()
        sender.state = viewModel.isWanderingEnabled ? .on : .off
    }
    
    @objc private func resetPosition() {
        guard let screen = NSScreen.main else { return }
        let screenFrame = screen.visibleFrame
        let windowFrame = window.frame
        let centerX = screenFrame.midX - windowFrame.width / 2
        let centerY = screenFrame.midY - windowFrame.height / 2
        window.setFrameOrigin(NSPoint(x: centerX, y: centerY))
    }
    
    @objc private func checkUpdates() {
        AutoUpdater.shared.checkForUpdates(manual: true)
    }
    
    @objc private func toggleAutoUpdate(_ sender: NSMenuItem) {
        AutoUpdater.shared.isAutoUpdateEnabled.toggle()
        sender.state = AutoUpdater.shared.isAutoUpdateEnabled ? .on : .off
    }
    
    @objc private func toggleLaunchAtLogin(_ sender: NSMenuItem) {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
                sender.state = .off
            } else {
                try SMAppService.mainApp.register()
                sender.state = .on
            }
        } catch {
            print("Launch at login error: \(error)")
        }
    }
    
    @objc private func quitApp() { NSApplication.shared.terminate(nil) }
}
