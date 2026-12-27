import SwiftUI
import AppKit

/// Tüm piksel-art sprite karelerini önbellekte tutarak 0ms kare değişimi sağlar.
final class SpriteManager {
    static let shared = SpriteManager()
    private var cache: [String: NSImage] = [:]
    
    func preloadAll() {
        var names = Set<String>()
        for state in CatState.allCases {
            for frame in state.spriteFrames {
                names.insert(frame)
            }
        }
        for name in names {
            _ = getImage(named: name)
        }
    }
    
    func getImage(for state: CatState) -> NSImage {
        return getImage(named: state.spriteFileName)
    }
    
    func getImage(named spriteName: String) -> NSImage {
        if let cached = cache[spriteName] {
            return cached
        }
        
        var loadedImage: NSImage?
        
        // Önce .app bundle içinden oku
        if let bundlePath = Bundle.main.resourcePath {
            let path = "\(bundlePath)/Sprites/\(spriteName).png"
            if FileManager.default.fileExists(atPath: path) {
                loadedImage = NSImage(contentsOfFile: path)
            }
        }
        
        // Bundle içinde yoksa (geliştirme / swift run ortamı) çalışma dizininden dene
        if loadedImage == nil {
            let cwd = FileManager.default.currentDirectoryPath
            let path = "\(cwd)/Resources/Sprites/\(spriteName).png"
            if FileManager.default.fileExists(atPath: path) {
                loadedImage = NSImage(contentsOfFile: path)
            }
        }
        
        guard let image = loadedImage else {
            return NSImage(systemSymbolName: "cat.fill", accessibilityDescription: nil) ?? NSImage()
        }
        
        cache[spriteName] = image
        return image
    }
}

/// Kare-kare piksel animasyonlu ve piksel parçacık efektli kedi görünümü.
struct CatDrawingView: View {
    @ObservedObject var viewModel: CatViewModel
    
    private let spriteSize: CGFloat = 128
    
    var body: some View {
        ZStack {
            switch viewModel.state {
            case .working:
                workingView
            case .overwhelmed:
                overwhelmedView
            case .haughty:
                haughtyView
            case .rageQuit:
                rageQuitView
            default:
                normalAnimatedView
            }
            
            // Piksel parçacık efektleri (Zzz, uçuşan piksel kalpler, kızgınlık işareti)
            pixelParticlesOverlay
            
            // Ekran tırmalama piksel pençe izleri
            if viewModel.scratchSwipeCount > 0 && viewModel.scratchMarksOpacity > 0.01 {
                pixelScratchMarksOverlay
            }
        }
        .frame(width: spriteSize + 36, height: spriteSize + 70)
    }
    
    // MARK: - Normal / Multi-Frame Animated View
    
    private var normalAnimatedView: some View {
        ZStack {
            // Yumuşak poz geçişi için bir önceki kare (solarak kaybolur)
            if let prev = viewModel.previousSpriteName, viewModel.transitionBlend < 0.99 {
                Image(nsImage: SpriteManager.shared.getImage(named: prev))
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: spriteSize, height: spriteSize)
                    .opacity(1.0 - viewModel.transitionBlend)
            }
            
            spriteImage
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: spriteSize, height: spriteSize)
                .opacity(viewModel.previousSpriteName != nil ? viewModel.transitionBlend : 1.0)
        }
        .rotationEffect(.degrees(viewModel.tiltDegrees), anchor: .bottom)
        .scaleEffect(
            x: viewModel.facingDirection * viewModel.squashX * viewModel.breatheScale,
            y: viewModel.squashY * viewModel.breatheScale,
            anchor: .bottom
        )
        .offset(
            x: viewModel.vibrationOffset + viewModel.playOffsetX,
            y: viewModel.playBounceOffset + viewModel.transitionOffsetY
        )
    }
    
    // MARK: - Working Durumu (Kod / Dilekçe Yazma)
    
    private var workingView: some View {
        VStack(spacing: -8) {
            ZStack {
                spriteImage
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: spriteSize, height: spriteSize)
                    .offset(y: viewModel.typingOffset)
                
                // Klavyede sırayla basan minik piksel patiler
                HStack(spacing: 18) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color(red: 0.94, green: 0.80, blue: 0.62))
                        .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color(red: 0.22, green: 0.08, blue: 0.05), lineWidth: 2))
                        .frame(width: 12, height: 10)
                        .offset(y: viewModel.typingStep % 2 == 0 ? 48 : 42)
                    
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color(red: 0.94, green: 0.80, blue: 0.62))
                        .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color(red: 0.22, green: 0.08, blue: 0.05), lineWidth: 2))
                        .frame(width: 12, height: 10)
                        .offset(y: viewModel.typingStep % 2 == 1 ? 48 : 42)
                }
                .offset(x: -10)
            }
            
            laptopView(animatedStep: viewModel.typingStep)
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
        .offset(x: viewModel.shakeOffset)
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
            .scaleEffect(x: viewModel.headTurnDirection, y: 1)
            
            ZStack {
                RoundedRectangle(cornerRadius: 6).fill(Color(red: 0.85, green: 0.65, blue: 0.45)).frame(width: 30, height: 12).rotationEffect(.degrees(-20)).offset(x: -10, y: 25)
                RoundedRectangle(cornerRadius: 6).fill(Color(red: 0.85, green: 0.65, blue: 0.45)).frame(width: 30, height: 12).rotationEffect(.degrees(20)).offset(x: 10, y: 25)
            }
            .scaleEffect(x: viewModel.headTurnDirection, y: 1)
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
            
            laptopView(animatedStep: 0)
                .offset(y: -20 - (viewModel.laptopFlyProgress * 300))
                .rotationEffect(.degrees(viewModel.laptopRotation))
                .opacity(Double(1.0 - viewModel.laptopFlyProgress))
        }
    }
    
    // MARK: - Pixel Particle Effects
    
    @ViewBuilder
    private var pixelParticlesOverlay: some View {
        if viewModel.state == .sleeping {
            sleepingZzzParticles
        } else if viewModel.state == .purring {
            purringHeartParticles
        } else if viewModel.state == .angry {
            angrySparkParticles
        }
    }
    
    private var sleepingZzzParticles: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { i in
                let cycle = (viewModel.particlePhase * 0.45 + Double(i) * 0.33).truncatingRemainder(dividingBy: 1.0)
                // Piksel estetiği için adımlı (quantized) hareket
                let stepped = floor(cycle * 10.0) / 10.0
                let xDrift = CGFloat(stepped * 22.0) * viewModel.facingDirection
                let yRise = CGFloat(-stepped * 42.0)
                let opacity = stepped < 0.15 ? (stepped / 0.15) : (stepped > 0.75 ? max(0, (1.0 - stepped) / 0.25) : 1.0)
                
                Text(i == 0 ? "Z" : "z")
                    .font(.system(size: i == 0 ? 15 : 11, weight: .black, design: .monospaced))
                    .foregroundColor(Color(red: 0.98, green: 0.95, blue: 0.85))
                    .shadow(color: Color(red: 0.22, green: 0.08, blue: 0.05), radius: 0, x: 1.5, y: 1.5)
                    .shadow(color: Color(red: 0.22, green: 0.08, blue: 0.05), radius: 0, x: -1, y: -1)
                    .offset(x: (-26 * viewModel.facingDirection) + xDrift, y: -38 + yRise)
                    .opacity(opacity)
            }
        }
        .allowsHitTesting(false)
    }
    
    private var purringHeartParticles: some View {
        ZStack {
            ForEach(0..<2, id: \.self) { i in
                let cycle = (viewModel.particlePhase * 0.65 + Double(i) * 0.5).truncatingRemainder(dividingBy: 1.0)
                let stepped = floor(cycle * 8.0) / 8.0
                let xWave = CGFloat(sin(stepped * .pi * 2) * 8.0) + (i == 0 ? -36 : 36)
                let yRise = CGFloat(-stepped * 36.0)
                let opacity = stepped < 0.15 ? (stepped / 0.15) : (stepped > 0.7 ? max(0, (1.0 - stepped) / 0.3) : 0.95)
                
                pixelMiniHeart
                    .offset(x: xWave, y: -44 + yRise)
                    .opacity(opacity)
            }
        }
        .allowsHitTesting(false)
    }
    
    private var pixelMiniHeart: some View {
        VStack(spacing: 0) {
            HStack(spacing: 2) {
                Rectangle().fill(Color(red: 0.95, green: 0.45, blue: 0.55)).frame(width: 4, height: 2)
                Rectangle().fill(Color(red: 0.95, green: 0.45, blue: 0.55)).frame(width: 4, height: 2)
            }
            Rectangle().fill(Color(red: 0.95, green: 0.45, blue: 0.55)).frame(width: 10, height: 2)
            Rectangle().fill(Color(red: 0.95, green: 0.45, blue: 0.55)).frame(width: 6, height: 2)
            Rectangle().fill(Color(red: 0.95, green: 0.45, blue: 0.55)).frame(width: 2, height: 2)
        }
        .shadow(color: Color(red: 0.25, green: 0.08, blue: 0.06), radius: 0, x: 1, y: 1)
    }
    
    private var angrySparkParticles: some View {
        let pulse = Int(viewModel.particlePhase * 6) % 2 == 0
        return ZStack {
            // Piksel "!" kıvılcımı
            VStack(spacing: 2) {
                Rectangle()
                    .fill(Color(red: 0.85, green: 0.18, blue: 0.22))
                    .frame(width: 4, height: pulse ? 12 : 9)
                Rectangle()
                    .fill(Color(red: 0.85, green: 0.18, blue: 0.22))
                    .frame(width: 4, height: 4)
            }
            .shadow(color: Color(red: 0.2, green: 0.05, blue: 0.05), radius: 0, x: 1.5, y: 1.5)
            .offset(x: -48 * viewModel.facingDirection, y: pulse ? -52 : -48)
        }
        .allowsHitTesting(false)
    }
    
    // MARK: - Pixel Screen Scratch Marks (Ekran Tırmalama İzleri)
    
    private var pixelScratchMarksOverlay: some View {
        ZStack {
            ForEach(0..<min(3, viewModel.scratchSwipeCount), id: \.self) { slashIdx in
                pixelClawSlash(index: slashIdx)
                    .offset(
                        x: CGFloat(-22 + slashIdx * 16) * viewModel.facingDirection,
                        y: CGFloat(-18 + slashIdx * 6)
                    )
            }
        }
        .opacity(viewModel.scratchMarksOpacity)
        .allowsHitTesting(false)
    }
    
    private func pixelClawSlash(index: Int) -> some View {
        let stepCount = index == 1 ? 11 : 9
        return ZStack {
            ForEach(0..<stepCount, id: \.self) { s in
                let pxSize: CGFloat = (s == 0 || s == stepCount - 1) ? 3.5 : 5.0
                let dx = CGFloat(s) * 2.8 * viewModel.facingDirection
                let dy = CGFloat(s) * 4.4 - CGFloat(stepCount) * 2.2
                
                // Hem açık hem koyu duvar kağıtlarında net görünen piksel cam çizik izi
                Rectangle()
                    .fill(Color(red: 0.22, green: 0.09, blue: 0.07).opacity(0.65))
                    .frame(width: pxSize + 2.5, height: pxSize + 2.5)
                    .offset(x: dx + 1, y: dy + 1)
                
                Rectangle()
                    .fill(Color(red: 0.96, green: 0.98, blue: 1.0))
                    .frame(width: pxSize, height: pxSize)
                    .offset(x: dx, y: dy)
            }
        }
    }
    
    // MARK: - Animated Laptop Component
    
    private func laptopView(animatedStep: Int) -> some View {
        let widths: [CGFloat] = [28, 20, 34, 16, 26, 22, 30, 18]
        let colors: [Color] = [
            .green,
            Color(red: 0.3, green: 0.8, blue: 1.0),
            .green,
            Color(red: 1.0, green: 0.7, blue: 0.3),
            Color(red: 0.3, green: 0.8, blue: 1.0),
            .green,
            Color(red: 0.95, green: 0.4, blue: 0.45),
            Color(red: 0.3, green: 0.8, blue: 1.0)
        ]
        
        return VStack(spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: 4).fill(Color(white: 0.25)).frame(width: 56, height: 38)
                RoundedRectangle(cornerRadius: 2).fill(Color(red: 0.08, green: 0.08, blue: 0.15)).frame(width: 50, height: 32)
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(0..<6, id: \.self) { row in
                        let idx = (row + animatedStep) % widths.count
                        codeLineView(width: widths[idx], color: colors[idx])
                    }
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
        RoundedRectangle(cornerRadius: 0.5).fill(color.opacity(0.85)).frame(width: width, height: 1.5)
    }
    
    // MARK: - Current Sprite Frame
    
    private var spriteImage: Image {
        return Image(nsImage: SpriteManager.shared.getImage(named: viewModel.currentSpriteName))
    }
}
