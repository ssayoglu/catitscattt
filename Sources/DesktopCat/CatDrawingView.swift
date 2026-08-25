import SwiftUI
import AppKit

/// Görüntüleri bellekte tutarak disk okumasını ve Flood-fill işlemini saniyede 60 kez yapılmaktan kurtarır.
final class SpriteManager {
    static let shared = SpriteManager()
    private var cache: [String: NSImage] = [:]
    
    func getImage(for state: CatState) -> NSImage {
        let spriteName = state.spriteFileName
        
        // Eğer daha önce işlenip belleğe alındıysa doğrudan onu döndür
        if let cached = cache[spriteName] {
            return cached
        }
        
        var loadedImage: NSImage?
        
        // Önce paket içinden (bundle) oku
        if let bundlePath = Bundle.main.resourcePath {
            let path = "\(bundlePath)/Sprites/\(spriteName).png"
            if FileManager.default.fileExists(atPath: path) {
                loadedImage = NSImage(contentsOfFile: path)
            }
        }
        
        // Bundle içinde yoksa (Xcode veya derleme dizini) lokal yoldan dene
        if loadedImage == nil {
            let path = "/Users/serkansayoglu/Documents/antigravity/vibrant-davinci/DesktopCat/Resources/Sprites/\(spriteName).png"
            if FileManager.default.fileExists(atPath: path) {
                loadedImage = NSImage(contentsOfFile: path)
            }
        }
        
        // Hala resim yoksa sistemin kedi ikonunu (beyaz kedi) döndür
        guard let image = loadedImage else {
            return NSImage(systemSymbolName: "cat.fill", accessibilityDescription: nil) ?? NSImage()
        }
        
        let safeStates: [CatState] = [.idle, .working, .overwhelmed, .haughty, .rageQuit]
        
        // Arka planı temiz olan görseller
        if safeStates.contains(state) {
            cache[spriteName] = image
            return image
        }
        
        // Sadece bir kez Flood-fill ile arka planı temizle ve belleğe kaydet
        let processed = removeBackgroundFloodFill(from: image)
        cache[spriteName] = processed
        return processed
    }
    
    private func removeBackgroundFloodFill(from image: NSImage) -> NSImage {
        guard let tiffData = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData),
              let cgImage = bitmap.cgImage else { return image }
        
        let width = cgImage.width
        let height = cgImage.height
        let bytesPerPixel = 4
        
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: bytesPerPixel * width, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return image }
        
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let data = context.data else { return image }
        let pixelData = data.bindMemory(to: UInt8.self, capacity: width * height * bytesPerPixel)
        
        func isBg(_ idx: Int) -> Bool {
            let offset = idx * bytesPerPixel
            let r = Int(pixelData[offset]), g = Int(pixelData[offset + 1]), b = Int(pixelData[offset + 2])
            let isNeutral = abs(r - g) < 35 && abs(g - b) < 35 && abs(r - b) < 35
            return isNeutral
        }
        
        var visited = [Bool](repeating: false, count: width * height)
        var queue = [Int]()
        
        for x in 0..<width {
            if isBg(x) { visited[x] = true; queue.append(x) }
            let b = (height - 1) * width + x
            if isBg(b) { visited[b] = true; queue.append(b) }
        }
        for y in 0..<height {
            let l = y * width
            if isBg(l) { visited[l] = true; queue.append(l) }
            let r = y * width + (width - 1)
            if isBg(r) { visited[r] = true; queue.append(r) }
        }
        
        var qi = 0
        while qi < queue.count {
            let idx = queue[qi]
            qi += 1
            
            let x = idx % width, y = idx / width
            let off = idx * bytesPerPixel
            pixelData[off] = 0; pixelData[off+1] = 0; pixelData[off+2] = 0; pixelData[off+3] = 0
            
            for (nx, ny) in [(x-1,y), (x+1,y), (x,y-1), (x,y+1)] {
                if nx >= 0 && nx < width && ny >= 0 && ny < height {
                    let nidx = ny * width + nx
                    if !visited[nidx] && isBg(nidx) {
                        visited[nidx] = true
                        queue.append(nidx)
                    }
                }
            }
        }
        
        guard let processedCGImage = context.makeImage() else { return image }
        return NSImage(cgImage: processedCGImage, size: NSSize(width: width, height: height))
    }
}

/// Sprite tabanlı kedi görüntüsü.
struct CatDrawingView: View {
    let state: CatState
    let vibrationOffset: CGFloat
    let playBounceOffset: CGFloat
    let breatheScale: CGFloat
    let typingOffset: CGFloat
    let shakeOffset: CGFloat
    let headTurnDirection: CGFloat
    let laptopFlyProgress: CGFloat
    let laptopRotation: Double
    @ObservedObject var viewModel: CatViewModel
    
    private let spriteSize: CGFloat = 128
    
    var body: some View {
        ZStack {
            if state == .working {
                workingView
            } else if state == .overwhelmed {
                overwhelmedView
            } else if state == .haughty {
                haughtyView
            } else if state == .rageQuit {
                rageQuitView
            } else {
                normalView
            }
        }
        .frame(width: spriteSize + 20, height: spriteSize + 60)
    }
    
    // MARK: - Normal Durum
    
    private var normalView: some View {
        spriteImage
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fit)
            .frame(width: spriteSize, height: spriteSize)
            .offset(x: vibrationOffset, y: playBounceOffset)
            .scaleEffect(breatheScale)
    }
    
    // MARK: - Working Durumu
    
    private var workingView: some View {
        VStack(spacing: -8) {
            spriteImage
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: spriteSize, height: spriteSize)
                .offset(y: typingOffset)
            
            laptopView
                .offset(y: -20)
        }
    }
    
    // MARK: - Overwhelmed Durumu
    
    private var overwhelmedView: some View {
        ZStack {
            spriteImage
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: spriteSize, height: spriteSize)
            
            ZStack {
                RoundedRectangle(cornerRadius: 6).fill(Color(red: 0.95, green: 0.90, blue: 0.82)).frame(width: 38, height: 22).offset(y: -10)
                Text(">  <").font(.system(size: 22, weight: .heavy)).foregroundColor(Color(red: 0.2, green: 0.15, blue: 0.1)).offset(x: 0, y: -10)
            }
            
            HStack(spacing: 36) {
                RoundedRectangle(cornerRadius: 8).fill(Color(red: 0.9, green: 0.7, blue: 0.5)).frame(width: 14, height: 24).rotationEffect(.degrees(15))
                RoundedRectangle(cornerRadius: 8).fill(Color(red: 0.9, green: 0.7, blue: 0.5)).frame(width: 14, height: 24).rotationEffect(.degrees(-15))
            }
            .offset(y: -28)
        }
        .offset(x: shakeOffset)
    }
    
    // MARK: - Haughty Durumu
    
    private var haughtyView: some View {
        ZStack {
            ZStack {
                spriteImage
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: spriteSize, height: spriteSize)
                
                ZStack {
                    RoundedRectangle(cornerRadius: 6).fill(Color(red: 0.95, green: 0.90, blue: 0.82)).frame(width: 38, height: 22).offset(y: -10)
                    Text("-  -").font(.system(size: 24, weight: .bold)).foregroundColor(Color(red: 0.2, green: 0.15, blue: 0.1)).offset(x: 0, y: -12)
                }
            }
            .scaleEffect(x: headTurnDirection, y: 1)
            
            ZStack {
                RoundedRectangle(cornerRadius: 6).fill(Color(red: 0.85, green: 0.65, blue: 0.45)).frame(width: 30, height: 12).rotationEffect(.degrees(-20)).offset(x: -10, y: 25)
                RoundedRectangle(cornerRadius: 6).fill(Color(red: 0.85, green: 0.65, blue: 0.45)).frame(width: 30, height: 12).rotationEffect(.degrees(20)).offset(x: 10, y: 25)
            }
            .scaleEffect(x: headTurnDirection, y: 1)
        }
    }
    
    // MARK: - Rage Quit Durumu
    
    private var rageQuitView: some View {
        ZStack {
            VStack(spacing: -8) {
                ZStack {
                    spriteImage
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(width: spriteSize, height: spriteSize)
                    
                    ZStack {
                        RoundedRectangle(cornerRadius: 6).fill(Color(red: 0.95, green: 0.90, blue: 0.82)).frame(width: 44, height: 24).offset(y: -10)
                        Text("🌀  🌀").font(.system(size: 16)).offset(x: 0, y: -10)
                    }
                    
                    HStack(spacing: 40) {
                        RoundedRectangle(cornerRadius: 6).fill(Color(red: 0.85, green: 0.65, blue: 0.45)).frame(width: 12, height: 26).rotationEffect(.degrees(-30))
                        RoundedRectangle(cornerRadius: 6).fill(Color(red: 0.85, green: 0.65, blue: 0.45)).frame(width: 12, height: 26).rotationEffect(.degrees(30))
                    }
                    .offset(y: 15)
                }
                Color.clear.frame(height: 38)
            }
            
            laptopView
                .offset(y: -20 - (laptopFlyProgress * 300))
                .rotationEffect(.degrees(laptopRotation))
                .opacity(Double(1.0 - laptopFlyProgress))
        }
    }
    
    // MARK: - Components
    
    private var laptopView: some View {
        VStack(spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: 4).fill(Color(white: 0.25)).frame(width: 56, height: 38)
                RoundedRectangle(cornerRadius: 2).fill(Color(red: 0.08, green: 0.08, blue: 0.15)).frame(width: 50, height: 32)
                VStack(alignment: .leading, spacing: 3) {
                    codeLineView(width: 28, color: .green)
                    codeLineView(width: 20, color: Color(red: 0.3, green: 0.8, blue: 1.0))
                    codeLineView(width: 32, color: .green)
                    codeLineView(width: 15, color: Color(red: 1.0, green: 0.7, blue: 0.3))
                    codeLineView(width: 24, color: Color(red: 0.3, green: 0.8, blue: 1.0))
                    codeLineView(width: 18, color: .green)
                }
                .frame(width: 44, alignment: .leading)
            }
            Rectangle().fill(Color(white: 0.5)).frame(width: 40, height: 1.5)
            ZStack {
                RoundedRectangle(cornerRadius: 2).fill(Color(white: 0.62)).frame(width: 60, height: 8)
                RoundedRectangle(cornerRadius: 1).fill(Color(white: 0.55)).frame(width: 16, height: 4)
            }
        }
    }
    
    private func codeLineView(width: CGFloat, color: Color) -> some View {
        RoundedRectangle(cornerRadius: 0.5).fill(color.opacity(0.8)).frame(width: width, height: 1.5)
    }
    
    // MARK: - Cached Sprite
    
    private var spriteImage: Image {
        return Image(nsImage: SpriteManager.shared.getImage(for: state))
    }
}
