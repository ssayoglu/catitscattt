import AppKit
import SwiftUI

/// Sürüklenebilir, hover takipli NSHostingView alt sınıfı.
/// Mouse olaylarını yakalayarak ViewModel'e iletir ve pencereyi elle sürükler.
/// NSTrackingArea kullanarak hover giriş/çıkışını takip eder.
final class DraggableHostingView<Content: View>: NSHostingView<Content> {
    
    // MARK: - Callbacks
    
    var onDragStart: (() -> Void)?
    var onDragEnd: (() -> Void)?
    var onTap: (() -> Void)?
    var onHoverEnter: (() -> Void)?
    var onHoverExit: (() -> Void)?
    var onDragPositionUpdate: ((CGFloat) -> Void)? // Haughty yönü için
    
    // MARK: - Private State
    
    private var isDragging = false
    private var initialMouseLocation: NSPoint = .zero
    private var initialWindowOrigin: NSPoint = .zero
    private var trackingArea: NSTrackingArea?
    
    /// Kedinin gerçek görsel alanını kapsayan etkileşim kutusu (boş şeffaf kenarlarda yanlış hover tetiklemez)
    private var interactiveRect: NSRect {
        let insetX = max(0, (bounds.width - 144) / 2)
        let insetY = max(0, (bounds.height - 170) / 2)
        return bounds.insetBy(dx: insetX, dy: insetY)
    }
    
    // MARK: - NSTrackingArea
    
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        
        let area = NSTrackingArea(
            rect: interactiveRect,
            options: [
                .mouseEnteredAndExited,
                .activeAlways
            ],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }
    
    // MARK: - Mouse Events
    
    override func mouseDown(with event: NSEvent) {
        isDragging = false
        initialMouseLocation = NSEvent.mouseLocation
        initialWindowOrigin = window?.frame.origin ?? .zero
    }
    
    override func mouseDragged(with event: NSEvent) {
        let currentLocation = NSEvent.mouseLocation
        let dx = currentLocation.x - initialMouseLocation.x
        let dy = currentLocation.y - initialMouseLocation.y
        
        // Sürükleme eşiği (3 piksel)
        if !isDragging && (abs(dx) > 3 || abs(dy) > 3) {
            isDragging = true
            onDragStart?()
        }
        
        if isDragging {
            let newOrigin = NSPoint(
                x: initialWindowOrigin.x + dx,
                y: initialWindowOrigin.y + dy
            )
            window?.setFrameOrigin(newOrigin)
            
            // X eksenindeki değişimi bildir (Haughty durumunda kafayı ters yöne çevirmek için)
            onDragPositionUpdate?(dx)
        }
    }
    
    override func mouseUp(with event: NSEvent) {
        if isDragging {
            isDragging = false
            onDragEnd?()
        } else {
            // Sürükleme yapılmadıysa, bu bir tıklamadır
            onTap?()
        }
    }
    
    override func mouseEntered(with event: NSEvent) {
        onHoverEnter?()
    }
    
    override func mouseExited(with event: NSEvent) {
        onHoverExit?()
    }
    
    // MARK: - Hit Testing
    
    override func hitTest(_ point: NSPoint) -> NSView? {
        let localPoint = convert(point, from: superview)
        if interactiveRect.contains(localPoint) {
            return self
        }
        return nil
    }
}
