import Foundation
import Combine
import AppKit
import SwiftUI

/// Kedinin durum yönetimini, yumuşak poz geçişlerini, kare-kare piksel animasyonlarını ve masaüstü yürüme fiziğini kontrol eden ViewModel.
final class CatViewModel: ObservableObject {
    
    @Published var state: CatState = .idle
    @Published var currentSpriteName: String = "cat_idle"
    @Published var previousSpriteName: String? = nil
    @Published var transitionBlend: Double = 1.0
    
    @Published var isDragging: Bool = false
    @Published var isHovering: Bool = false
    
    /// 1.0 = sola bakıyor (sprite'ların doğal yönü), -1.0 = sağa bakıyor
    @Published var facingDirection: CGFloat = 1.0
    
    // Fizik, geçiş ve organik hareket değerleri
    @Published var vibrationOffset: CGFloat = 0
    @Published var playOffsetX: CGFloat = 0
    @Published var playBounceOffset: CGFloat = 0
    @Published var transitionOffsetY: CGFloat = 0
    @Published var tiltDegrees: Double = 0
    @Published var breatheScale: CGFloat = 1.0
    @Published var squashX: CGFloat = 1.0
    @Published var squashY: CGFloat = 1.0
    @Published var typingOffset: CGFloat = 0
    @Published var typingStep: Int = 0
    @Published var shakeOffset: CGFloat = 0
    @Published var headTurnDirection: CGFloat = 1.0
    @Published var laptopFlyProgress: CGFloat = 0
    @Published var laptopRotation: Double = 0
    
    /// Piksel parçacık animasyonu (Zzz, kalp, öfke işareti) için faz sayacı
    @Published var particlePhase: Double = 0
    
    /// Ekran tırmalama izleri (0...3 çizik) ve görünürlüğü
    @Published var scratchSwipeCount: Int = 0
    @Published var scratchMarksOpacity: Double = 0.0
    
    /// Masaüstünde gezinme ayarı
    var isWanderingEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isWanderingEnabled, forKey: "DesktopCat.wanderingEnabled")
            if !isWanderingEnabled && state == .walking {
                stopWalkingAndRest()
            }
        }
    }
    
    // Pencere koordinat köprüleri (AppDelegate tarafından bağlanır)
    var getWindowFrame: (() -> NSRect)?
    var getScreenVisibleFrame: (() -> NSRect)?
    var moveWindowOrigin: ((NSPoint) -> Void)?
    
    // Zamanlayıcılar
    private var behaviorTimer: Timer?
    private var stateDurationTimer: Timer?
    private var frameTimer: Timer?
    private var actionTimer: Timer?
    private var breathingTimer: Timer?
    private var walkMoveTimer: Timer?
    private var idleLifeTimer: Timer?
    private var particleTimer: Timer?
    
    private var lastInteraction: Date = Date()
    private var lastUserAttention: Date = Date()
    private var nextBehaviorDelay: TimeInterval = 5.0
    private var frameIndex: Int = 0
    private var transitionToken: UUID = UUID()
    
    // Mouse hareketsizlik takibi (1 dk hareketsiz kalınca imlece doğru yürüme)
    private var lastMousePosition: NSPoint = NSEvent.mouseLocation
    private var lastMouseMoveDate: Date = Date()
    private var hasWalkedToIdleMouse: Bool = false
    private let mouseIdleWalkThreshold: TimeInterval = 60.0
    
    // Yürüme hedefi ve yumuşak hızlanma/yavaşlama
    private var walkTargetOrigin: NSPoint?
    private var walkStartTime: Date = Date()
    private var walkStepCount: Int = 0
    private let maxWalkSpeed: CGFloat = 2.35 // 60fps * 2.35 ≈ 140 pt/sn (doğal yürüyüş)
    
    // Etkileşim zamanlayıcıları
    private var purringStartTime: Date?
    private var purringCheckTimer: Timer?
    private var clickTimestamps: [Date] = []
    
    private var dragStartTime: Date?
    private var dragCheckTimer: Timer?
    private var wasWorkingBeforeDrag: Bool = false
    private var laptopAnimTimer: Timer?
    private var lastDragDeltaX: CGFloat = 0
    private var sleepHoverTimer: Timer?
    
    init() {
        if UserDefaults.standard.object(forKey: "DesktopCat.wanderingEnabled") == nil {
            self.isWanderingEnabled = true
        } else {
            self.isWanderingEnabled = UserDefaults.standard.bool(forKey: "DesktopCat.wanderingEnabled")
        }
        
        SpriteManager.shared.preloadAll()
        
        startBehaviorTimer()
        startAnimationForState(.idle)
        startParticleClock()
    }
    
    deinit {
        invalidateAllTimers()
    }
    
    private func invalidateAllTimers() {
        behaviorTimer?.invalidate()
        stateDurationTimer?.invalidate()
        frameTimer?.invalidate()
        actionTimer?.invalidate()
        breathingTimer?.invalidate()
        walkMoveTimer?.invalidate()
        idleLifeTimer?.invalidate()
        particleTimer?.invalidate()
        purringCheckTimer?.invalidate()
        dragCheckTimer?.invalidate()
        laptopAnimTimer?.invalidate()
        sleepHoverTimer?.invalidate()
    }
    
    /// Menü açıkken bile takılmaması için zamanlayıcıları `.common` runloop modunda başlatır.
    private func makeTimer(interval: TimeInterval, repeats: Bool, block: @escaping (Timer) -> Void) -> Timer {
        let timer = Timer(timeInterval: interval, repeats: repeats, block: block)
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }
    
    // MARK: - Particle Clock
    
    private func startParticleClock() {
        particleTimer?.invalidate()
        particleTimer = makeTimer(interval: 0.08, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            self.particlePhase = (self.particlePhase + 0.08).truncatingRemainder(dividingBy: 1000)
        }
    }
    
    // MARK: - Behavior Timer
    
    private func startBehaviorTimer() {
        behaviorTimer?.invalidate()
        lastInteraction = Date()
        nextBehaviorDelay = 4.0
        
        behaviorTimer = makeTimer(interval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            
            // Global mouse hareketini takip et (izin gerektirmez)
            let currentMouse = NSEvent.mouseLocation
            if hypot(currentMouse.x - self.lastMousePosition.x, currentMouse.y - self.lastMousePosition.y) > 2.0 {
                self.lastMousePosition = currentMouse
                self.lastMouseMoveDate = Date()
                self.hasWalkedToIdleMouse = false
            }
            
            if self.isDragging { return }
            let elapsed = Date().timeIntervalSince(self.lastInteraction)
            let mouseIdleSeconds = Date().timeIntervalSince(self.lastMouseMoveDate)
            
            // 1. Mouse 1 dakika boyunca hareket etmediyse -> mouse imlecine doğru yürü!
            if self.isWanderingEnabled &&
               !self.hasWalkedToIdleMouse &&
               mouseIdleSeconds >= self.mouseIdleWalkThreshold &&
               (self.state == .idle || self.state == .lyingDown) {
                self.hasWalkedToIdleMouse = true
                self.startWalkingTowardMouse(mouseLocation: currentMouse)
                return
            }
            
            if self.state == .working && elapsed > 22 {
                self.transitionToState(.idle, duration: 0)
            } else if self.state == .idle {
                let ignoredSeconds = Date().timeIntervalSince(self.lastUserAttention)
                // Uzun süre ilgilenilmediyse günde 1-2 kez canı sıkılıp ekranı tırmalasın!
                if ignoredSeconds > 240 && self.canAutoScratchToday() && Int.random(in: 0..<180) == 0 {
                    self.triggerScreenScratch(isManual: false)
                } else if self.isWanderingEnabled && self.canDailyRandomWalkToday() && elapsed > self.nextBehaviorDelay && Int.random(in: 0..<25) == 0 {
                    // 2. Günde bir kez rastgele bir konuma yürüsün!
                    self.recordDailyRandomWalkToday()
                    self.startWalkingToRandomPoint()
                } else if elapsed > 65 {
                    // Uyumadan önce doğal şekilde önce uzanıp sonra kıvrılsın!
                    self.performSleepSequence(sleepDuration: Double.random(in: 50...95))
                } else if elapsed > self.nextBehaviorDelay {
                    let next = CatState.randomAwakeAutonomousState()
                    self.transitionToState(next, duration: Double.random(in: 7...13))
                }
            }
        }
    }
    
    // MARK: - Soft Posture Transitions (Yumuşak Ara Geçiş Motoru)
    
    /// İki farklı poz arasında yumuşak cross-blend + hazırlık (anticipation) + oturma (settle) uygular.
    private func crossBlendToSprite(_ newSprite: String, duration: TimeInterval = 0.24) {
        if currentSpriteName == newSprite {
            previousSpriteName = nil
            transitionBlend = 1.0
            return
        }
        previousSpriteName = currentSpriteName
        currentSpriteName = newSprite
        transitionBlend = 0.0
        withAnimation(.easeInOut(duration: duration)) {
            transitionBlend = 1.0
        }
    }
    
    /// Uykuya geçiş zinciri: idle -> yumuşak uzanma (cat_lying -> cat_lying_2) -> kıvrılıp uyuma!
    private func performSleepSequence(sleepDuration: TimeInterval) {
        let token = UUID()
        transitionToken = token
        
        // 1. Önce uzanıp gözlerini kapatsın (1.4 sn hazırlık)
        transitionToState(.lyingDown, duration: 0, keepToken: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) { [weak self] in
            guard let self = self, self.transitionToken == token, self.state == .lyingDown else { return }
            self.crossBlendToSprite("cat_lying_2", duration: 0.28)
        }
        // 2. Ardından kıvrılıp uykuya dalsın
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.45) { [weak self] in
            guard let self = self, self.transitionToken == token else { return }
            self.transitionToState(.sleeping, duration: sleepDuration)
        }
    }
    
    /// Uykudan uyanma zinciri: sleeping -> esneyerek uzanma (0.45 sn) -> hedef poz!
    private func wakeUpSoftly(into targetState: CatState, duration: TimeInterval, afterWake: (() -> Void)? = nil) {
        let token = UUID()
        transitionToken = token
        
        stopAnimations()
        stateDurationTimer?.invalidate()
        
        // Önce uyanıp uzanma ara pozu
        self.state = .lyingDown
        crossBlendToSprite("cat_lying", duration: 0.28)
        withAnimation(.easeInOut(duration: 0.22)) {
            squashX = 1.07
            squashY = 0.93
        }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.42) { [weak self] in
            guard let self = self, self.transitionToken == token else { return }
            self.transitionToState(targetState, duration: duration)
            afterWake?()
        }
    }
    
    private func transitionToState(_ newState: CatState, duration: TimeInterval, keepToken: Bool = false) {
        let oldState = self.state
        if !keepToken {
            transitionToken = UUID()
        }
        let token = transitionToken
        
        stopAnimations()
        purringCheckTimer?.invalidate()
        
        // İki poz arasındaki geçiş tipine göre hazırlık (anticipation) ve yumuşak oturma efekti
        let applyEnter = { [weak self] in
            guard let self = self, self.transitionToken == token else { return }
            self.state = newState
            self.frameIndex = 0
            
            let targetSprite = newState.spriteFileName
            let blendDuration: TimeInterval = (newState == .angry || newState == .rageQuit) ? 0.14 : 0.28
            self.crossBlendToSprite(targetSprite, duration: blendDuration)
            
            // Hedef poza göre yumuşak fiziksel oturma (settle)
            switch newState {
            case .lyingDown, .sleeping:
                self.transitionOffsetY = 5
                self.squashX = 1.08
                self.squashY = 0.91
                withAnimation(.spring(response: 0.42, dampingFraction: 0.65)) {
                    self.transitionOffsetY = 0
                    self.squashX = 1.0
                    self.squashY = 1.0
                    self.tiltDegrees = 0
                }
            case .playing:
                self.squashX = 1.08
                self.squashY = 0.92
                self.tiltDegrees = Double(-4.0 * self.facingDirection)
                withAnimation(.spring(response: 0.35, dampingFraction: 0.55)) {
                    self.squashX = 1.0
                    self.squashY = 1.0
                    self.tiltDegrees = 0
                }
            case .angry:
                self.squashX = 0.92
                self.squashY = 1.12
                withAnimation(.spring(response: 0.25, dampingFraction: 0.5)) {
                    self.squashX = 1.0
                    self.squashY = 1.0
                }
            case .idle:
                if oldState == .lyingDown || oldState == .sleeping {
                    // Yatarken doğrulup oturma hissi
                    self.transitionOffsetY = 4
                    self.squashX = 0.94
                    self.squashY = 1.07
                    withAnimation(.spring(response: 0.40, dampingFraction: 0.62)) {
                        self.transitionOffsetY = 0
                        self.squashX = 1.0
                        self.squashY = 1.0
                    }
                } else {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.65)) {
                        self.transitionOffsetY = 0
                        self.squashX = 1.0
                        self.squashY = 1.0
                        self.tiltDegrees = 0
                    }
                }
            default:
                withAnimation(.easeInOut(duration: 0.25)) {
                    self.transitionOffsetY = 0
                    self.squashX = 1.0
                    self.squashY = 1.0
                    self.tiltDegrees = 0
                }
            }
            
            self.startAnimationForState(newState)
            
            self.stateDurationTimer?.invalidate()
            if duration > 0 {
                self.stateDurationTimer = self.makeTimer(interval: duration, repeats: false) { [weak self] _ in
                    guard let self = self else { return }
                    if self.state == newState {
                        if newState == .sleeping {
                            self.wakeUpSoftly(into: .idle, duration: 0)
                        } else {
                            self.transitionToState(.idle, duration: 0)
                        }
                    }
                }
            } else {
                self.resetBehaviorTimer()
            }
        }
        
        // Oturma pozundan oynama veya yalanmaya geçerken kısa bir "hazırlık (anticipation)" hareketi!
        if oldState == .idle && (newState == .playing || newState == .grooming) {
            withAnimation(.easeIn(duration: 0.14)) {
                squashX = 1.07
                squashY = 0.93
                transitionOffsetY = 3
                tiltDegrees = newState == .playing ? Double(-3.5 * facingDirection) : Double(2.5 * facingDirection)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                applyEnter()
            }
        } else {
            applyEnter()
        }
    }
    
    // MARK: - Screen Scratching (Can Sıkıntısı: Günde 1-2 Kez Ekran Tırmalama)
    
    private func todayDateKey() -> String {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        return df.string(from: Date())
    }
    
    private func canAutoScratchToday() -> Bool {
        let defaults = UserDefaults.standard
        let today = todayDateKey()
        if defaults.string(forKey: "DesktopCat.scratchDate") != today {
            defaults.set(today, forKey: "DesktopCat.scratchDate")
            defaults.set(0, forKey: "DesktopCat.scratchCountToday")
            defaults.set(Int.random(in: 1...2), forKey: "DesktopCat.dailyScratchLimit")
            defaults.set(0.0, forKey: "DesktopCat.lastScratchTimestamp")
        }
        let count = defaults.integer(forKey: "DesktopCat.scratchCountToday")
        let limit = max(1, defaults.integer(forKey: "DesktopCat.dailyScratchLimit"))
        guard count < limit else { return false }
        
        // Aynı gün içinde ikinci tırmalama için en az 3 saat ara olsun
        let lastTs = defaults.double(forKey: "DesktopCat.lastScratchTimestamp")
        if lastTs > 0 && Date().timeIntervalSince1970 - lastTs < 3 * 3600 {
            return false
        }
        return true
    }
    
    private func recordAutoScratchToday() {
        let defaults = UserDefaults.standard
        let today = todayDateKey()
        if defaults.string(forKey: "DesktopCat.scratchDate") != today {
            defaults.set(today, forKey: "DesktopCat.scratchDate")
            defaults.set(1, forKey: "DesktopCat.scratchCountToday")
            defaults.set(Int.random(in: 1...2), forKey: "DesktopCat.dailyScratchLimit")
        } else {
            let count = defaults.integer(forKey: "DesktopCat.scratchCountToday")
            defaults.set(count + 1, forKey: "DesktopCat.scratchCountToday")
        }
        defaults.set(Date().timeIntervalSince1970, forKey: "DesktopCat.lastScratchTimestamp")
    }
    
    func triggerScreenScratch(isManual: Bool = true) {
        guard !isDragging else { return }
        if !isManual {
            recordAutoScratchToday()
        }
        
        let token = UUID()
        transitionToken = token
        
        stopAnimations()
        purringCheckTimer?.invalidate()
        stateDurationTimer?.invalidate()
        
        // 1. Önce ekrana dönüp yaramaz hazırlık pozu (anticipation)
        self.state = .scratching
        self.scratchSwipeCount = 0
        self.scratchMarksOpacity = 0.0
        self.crossBlendToSprite("cat_scratch_1", duration: 0.22)
        withAnimation(.easeInOut(duration: 0.18)) {
            self.squashX = 1.07
            self.squashY = 0.93
            self.tiltDegrees = Double(-3.0 * self.facingDirection)
        }
        
        // 2. 3 ritmik pati savurma (her savurmada ekrana 1 yeni piksel pençe izi!)
        let swipeTimes: [TimeInterval] = [0.35, 0.90, 1.45]
        for (idx, startTime) in swipeTimes.enumerated() {
            // Patiyi kaldır (hazırlık)
            if idx > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + startTime - 0.18) { [weak self] in
                    guard let self = self, self.transitionToken == token, self.state == .scratching else { return }
                    self.crossBlendToSprite("cat_scratch_1", duration: 0.08)
                    withAnimation(.easeOut(duration: 0.12)) {
                        self.playBounceOffset = -4.0
                        self.squashX = 0.95
                        self.squashY = 1.06
                        self.tiltDegrees = Double(-4.0 * self.facingDirection)
                    }
                }
            }
            // Aşağı tırmala!
            DispatchQueue.main.asyncAfter(deadline: .now() + startTime) { [weak self] in
                guard let self = self, self.transitionToken == token, self.state == .scratching else { return }
                self.crossBlendToSprite("cat_scratch_2", duration: 0.06)
                withAnimation(.spring(response: 0.18, dampingFraction: 0.45)) {
                    self.playBounceOffset = 3.0
                    self.playOffsetX = -3.0 * self.facingDirection
                    self.squashX = 1.09
                    self.squashY = 0.91
                    self.tiltDegrees = Double(3.5 * self.facingDirection)
                    self.scratchSwipeCount = idx + 1
                    self.scratchMarksOpacity = 1.0
                }
            }
        }
        
        // 3. Tırmalama bitince hiçbir şey yapmamış gibi masumca oturup göz kırpsın!
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.15) { [weak self] in
            guard let self = self, self.transitionToken == token, self.state == .scratching else { return }
            self.transitionToState(.idle, duration: 0)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                self?.performBlink(doubleBlink: true)
            }
        }
        
        // 4. Pençe izleri 2.5 sn ekranda kalıp ardından yumuşakça silinsin
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.4) { [weak self] in
            guard let self = self else { return }
            withAnimation(.easeOut(duration: 2.2)) {
                self.scratchMarksOpacity = 0.0
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 6.7) { [weak self] in
            guard let self = self, self.scratchMarksOpacity <= 0.01 else { return }
            self.scratchSwipeCount = 0
        }
    }
    
    // MARK: - Desktop Walking (İmlece Doğru Yürüme + Günde 1 Kez Rastgele Konum)
    
    private func canDailyRandomWalkToday() -> Bool {
        return UserDefaults.standard.string(forKey: "DesktopCat.randomWalkDate") != todayDateKey()
    }
    
    private func recordDailyRandomWalkToday() {
        UserDefaults.standard.set(todayDateKey(), forKey: "DesktopCat.randomWalkDate")
    }
    
    func triggerWalkNow() {
        guard !isDragging else { return }
        if state == .sleeping {
            wakeUpSoftly(into: .idle, duration: 0) { [weak self] in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    self?.startWalkingToRandomPoint()
                }
            }
            return
        }
        startWalkingToRandomPoint()
    }
    
    /// Mouse 1 dakika boyunca hareketsiz kaldığında imlecin hemen yanına doğru yürür.
    private func startWalkingTowardMouse(mouseLocation: NSPoint) {
        guard let windowFrame = getWindowFrame?(),
              let screenFrame = getScreenVisibleFrame?() else { return }
        
        let catCenter = NSPoint(x: windowFrame.midX, y: windowFrame.midY)
        let dxToMouse = mouseLocation.x - catCenter.x
        let dyToMouse = mouseLocation.y - catCenter.y
        
        // Zaten imlecin hemen yanındaysa yürümeye gerek yok; imlece dönüp göz kırpsın
        if hypot(dxToMouse, dyToMouse) < 95 {
            let lookDir: CGFloat = (dxToMouse >= 0) ? -1.0 : 1.0
            if lookDir != facingDirection {
                withAnimation(.easeInOut(duration: 0.22)) {
                    facingDirection = lookDir
                }
            }
            performBlink(doubleBlink: false)
            return
        }
        
        // İmlecin tam üstüne oturup hover tetiklememesi için ~85pt yanında dursun
        let sideOffset: CGFloat = (dxToMouse >= 0) ? -85 : 85
        let desiredCenterX = mouseLocation.x + sideOffset
        let desiredCenterY = mouseLocation.y
        
        let targetScreenFrame = NSScreen.screens.first(where: { $0.frame.contains(mouseLocation) })?.visibleFrame ?? screenFrame
        let marginX: CGFloat = 12
        let minX = targetScreenFrame.minX + marginX
        let maxX = max(minX + 10, targetScreenFrame.maxX - windowFrame.width - marginX)
        let minY = targetScreenFrame.minY + 10
        let maxY = max(minY + 10, targetScreenFrame.maxY - windowFrame.height - 10)
        
        let targetX = min(max(desiredCenterX - windowFrame.width / 2, minX), maxX)
        let targetY = min(max(desiredCenterY - windowFrame.height / 2, minY), maxY)
        let target = NSPoint(x: targetX, y: targetY)
        
        startWalking(to: target)
    }
    
    private func startWalkingToRandomPoint() {
        guard let windowFrame = getWindowFrame?(),
              let screenFrame = getScreenVisibleFrame?() else {
            transitionToState(.playing, duration: 8)
            return
        }
        
        let marginX: CGFloat = 18
        let minX = screenFrame.minX + marginX
        let maxX = max(minX + 20, screenFrame.maxX - windowFrame.width - marginX)
        let minY = screenFrame.minY + 12
        let maxY = max(minY + 20, min(screenFrame.maxY - windowFrame.height - 24, screenFrame.minY + screenFrame.height * 0.55))
        
        let currentOrigin = windowFrame.origin
        
        // Mevcut konumdan belirgin uzaklıkta (en az 220pt) yeni bir hedef seç
        var targetX = CGFloat.random(in: minX...maxX)
        for _ in 0..<8 {
            let candidate = CGFloat.random(in: minX...maxX)
            if abs(candidate - currentOrigin.x) >= 220 {
                targetX = candidate
                break
            }
        }
        
        let deltaY = CGFloat.random(in: -90...90)
        let targetY = min(max(currentOrigin.y + deltaY, minY), maxY)
        let target = NSPoint(x: targetX, y: targetY)
        
        startWalking(to: target)
    }
    
    private func startWalking(to target: NSPoint) {
        guard let currentOrigin = getWindowFrame?().origin else { return }
        let desiredFacing: CGFloat = (target.x >= currentOrigin.x) ? -1.0 : 1.0
        
        let token = UUID()
        transitionToken = token
        
        // ÖNCE eski animasyonları durdur, SONRA yeni hedefi ve yürüyüşü kur!
        stopAnimations()
        purringCheckTimer?.invalidate()
        stateDurationTimer?.invalidate()
        
        // 1. Yumuşak yön dönüşü + yürümeye kalkma hazırlığı (anticipation)
        let needsTurn = (desiredFacing != facingDirection)
        if needsTurn {
            withAnimation(.easeInOut(duration: 0.22)) {
                facingDirection = desiredFacing
            }
        }
        
        let prepDelay: TimeInterval
        if state == .lyingDown || state == .sleeping {
            crossBlendToSprite("cat_idle", duration: 0.22)
            withAnimation(.spring(response: 0.28, dampingFraction: 0.65)) {
                squashX = 0.94
                squashY = 1.07
                transitionOffsetY = -2
            }
            prepDelay = 0.28
        } else {
            withAnimation(.easeInOut(duration: 0.16)) {
                squashX = 1.06
                squashY = 0.94
                tiltDegrees = Double(-3.5 * desiredFacing)
            }
            prepDelay = needsTurn ? 0.22 : 0.16
        }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + prepDelay) { [weak self] in
            guard let self = self, self.transitionToken == token, !self.isDragging else { return }
            self.beginWalkLoop(to: target)
        }
    }
    
    private func beginWalkLoop(to target: NSPoint) {
        self.walkTargetOrigin = target
        self.walkStartTime = Date()
        self.walkStepCount = 0
        self.state = .walking
        self.frameIndex = 0
        
        // İlk adım karesine yumuşak geçiş
        self.crossBlendToSprite(CatState.walking.spriteFrames[0], duration: 0.18)
        withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) {
            self.squashX = 1.0
            self.squashY = 1.0
            self.transitionOffsetY = 0
            self.tiltDegrees = Double(-1.8 * self.facingDirection)
        }
        
        // 4 kareli piksel yürüyüş döngüsü (~6.5 FPS) + adım ritminde yumuşak gövde salınımı
        frameTimer = makeTimer(interval: 0.15, repeats: true) { [weak self] _ in
            guard let self = self, self.state == .walking else { return }
            let frames = CatState.walking.spriteFrames
            self.frameIndex = (self.frameIndex + 1) % frames.count
            self.walkStepCount += 1
            
            // Yürüyüş kareleri içinde piksel netliğini korumak için anında ama hafif gövde salınımlı geçiş
            self.previousSpriteName = nil
            self.transitionBlend = 1.0
            self.currentSpriteName = frames[self.frameIndex]
            
            let isPassingFrame = (self.frameIndex == 1 || self.frameIndex == 3)
            withAnimation(.easeInOut(duration: 0.14)) {
                self.playBounceOffset = isPassingFrame ? -2.2 : 0.4
                self.tiltDegrees = Double((isPassingFrame ? -2.4 : -0.8) * self.facingDirection)
            }
        }
        
        // 60 FPS yumuşak hızlanan (ease-in) ve hedefe yaklaşırken yavaşlayan (ease-out) pencere hareketi
        walkMoveTimer = makeTimer(interval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            guard let self = self, self.state == .walking,
                  let current = self.getWindowFrame?().origin,
                  let dest = self.walkTargetOrigin else { return }
            
            let dx = dest.x - current.x
            let dy = dest.y - current.y
            let dist = hypot(dx, dy)
            
            // Güvenlik: 14 saniyeden uzun sürerse (ör. ekran boyutu değişirse) kibarca dur
            if dist <= 2.5 || Date().timeIntervalSince(self.walkStartTime) > 14.0 {
                self.moveWindowOrigin?(dest)
                self.stopWalkingAndRest()
                return
            }
            
            // İlk 0.35sn yumuşak hızlanma + son 55pt yumuşak yavaşlama!
            let elapsed = Date().timeIntervalSince(self.walkStartTime)
            let rampIn = CGFloat(min(1.0, 0.35 + (elapsed / 0.35) * 0.65))
            let rampOut = min(1.0, max(0.32, dist / 55.0))
            let speed = self.maxWalkSpeed * min(rampIn, rampOut)
            
            let stepX = (dx / dist) * speed
            let stepY = (dy / dist) * speed
            let nextOrigin = NSPoint(x: current.x + stepX, y: current.y + stepY)
            self.moveWindowOrigin?(nextOrigin)
        }
    }
    
    private func stopWalkingAndRest() {
        let token = UUID()
        transitionToken = token
        
        walkMoveTimer?.invalidate()
        walkMoveTimer = nil
        walkTargetOrigin = nil
        
        // Yürüyüş bitince önce yumuşakça oturma pozuna (cat_idle) geçip nefes alsın!
        transitionToState(.idle, duration: 0, keepToken: true)
        triggerLandingSquash(intensity: 0.06)
        
        // Ardından %55 ihtimalle 0.7 sn sonra yumuşak bir geçişle başka bir harekete (yalanma, uzanma, oynama) geçsin
        let followUp = Int.random(in: 0..<10)
        if followUp >= 5 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) { [weak self] in
                guard let self = self, self.transitionToken == token, self.state == .idle, !self.isDragging else { return }
                if followUp < 7 {
                    self.transitionToState(.grooming, duration: Double.random(in: 5...9))
                } else if followUp < 9 {
                    self.transitionToState(.lyingDown, duration: Double.random(in: 7...11))
                } else {
                    self.transitionToState(.playing, duration: Double.random(in: 6...10))
                }
            }
        }
    }
    
    // MARK: - State Animations
    
    private func startAnimationForState(_ state: CatState) {
        frameTimer?.invalidate()
        actionTimer?.invalidate()
        breathingTimer?.invalidate()
        idleLifeTimer?.invalidate()
        
        switch state {
        case .idle:
            startBreathingAnimation(speed: 2.8, intensity: 0.014)
            scheduleNextIdleMicroAction()
            
        case .purring:
            let frames = CatState.purring.spriteFrames
            frameTimer = makeTimer(interval: 0.38, repeats: true) { [weak self] _ in
                guard let self = self, self.state == .purring else { return }
                self.frameIndex = (self.frameIndex + 1) % frames.count
                self.crossBlendToSprite(frames[self.frameIndex], duration: 0.12)
            }
            actionTimer = makeTimer(interval: 0.09, repeats: true) { [weak self] _ in
                self?.vibrationOffset = CGFloat.random(in: -0.8...0.8)
            }
            startBreathingAnimation(speed: 1.4, intensity: 0.018)
            
        case .grooming:
            let frames = CatState.grooming.spriteFrames
            frameTimer = makeTimer(interval: 0.46, repeats: true) { [weak self] _ in
                guard let self = self, self.state == .grooming else { return }
                self.frameIndex = (self.frameIndex + 1) % frames.count
                self.crossBlendToSprite(frames[self.frameIndex], duration: 0.14)
                withAnimation(.easeInOut(duration: 0.24)) {
                    self.playBounceOffset = (self.frameIndex == 0) ? -1.5 : 1.0
                    self.tiltDegrees = (self.frameIndex == 0) ? Double(-1.8 * self.facingDirection) : Double(1.2 * self.facingDirection)
                }
            }
            
        case .playing:
            let frames = CatState.playing.spriteFrames
            frameTimer = makeTimer(interval: 0.36, repeats: true) { [weak self] _ in
                guard let self = self, self.state == .playing else { return }
                self.frameIndex = (self.frameIndex + 1) % frames.count
                let isSwat = (self.frameIndex == 1)
                self.crossBlendToSprite(frames[self.frameIndex], duration: 0.10)
                withAnimation(.spring(response: 0.26, dampingFraction: 0.58)) {
                    self.playBounceOffset = isSwat ? -5.5 : 0.0
                    self.playOffsetX = isSwat ? (-4.5 * self.facingDirection) : 0.0
                    self.squashX = isSwat ? 1.05 : 0.98
                    self.squashY = isSwat ? 0.95 : 1.02
                    self.tiltDegrees = isSwat ? Double(-3.0 * self.facingDirection) : Double(1.5 * self.facingDirection)
                }
            }
            
        case .sleeping:
            let frames = CatState.sleeping.spriteFrames
            frameTimer = makeTimer(interval: 1.4, repeats: true) { [weak self] _ in
                guard let self = self, self.state == .sleeping else { return }
                self.frameIndex = (self.frameIndex + 1) % frames.count
                self.crossBlendToSprite(frames[self.frameIndex], duration: 0.45)
            }
            startBreathingAnimation(speed: 2.8, intensity: 0.022)
            
        case .lyingDown:
            startBreathingAnimation(speed: 3.2, intensity: 0.015)
            scheduleNextLyingMicroAction()
            
        case .angry:
            let frames = CatState.angry.spriteFrames
            frameTimer = makeTimer(interval: 0.25, repeats: true) { [weak self] _ in
                guard let self = self, self.state == .angry else { return }
                self.frameIndex = (self.frameIndex + 1) % frames.count
                self.crossBlendToSprite(frames[self.frameIndex], duration: 0.08)
            }
            actionTimer = makeTimer(interval: 0.07, repeats: true) { [weak self] _ in
                self?.vibrationOffset = CGFloat.random(in: -1.5...1.5)
            }
            
        case .working:
            actionTimer = makeTimer(interval: 0.14, repeats: true) { [weak self] _ in
                guard let self = self, self.state == .working else { return }
                self.typingStep = (self.typingStep + 1) % 8
                withAnimation(.easeInOut(duration: 0.1)) {
                    self.typingOffset = (self.typingStep % 2 == 0) ? -1.4 : 1.0
                }
                if self.typingStep == 0 {
                    self.crossBlendToSprite(Bool.random() ? "cat_idle" : "cat_idle_tail", duration: 0.18)
                }
            }
            
        case .overwhelmed:
            var dir: CGFloat = 1.0
            actionTimer = makeTimer(interval: 0.06, repeats: true) { [weak self] _ in
                dir *= -1
                self?.shakeOffset = dir * CGFloat.random(in: 2.5...4.0)
            }
            
        default:
            break
        }
    }
    
    /// Idle durumunda doğal göz kırpma, yumuşak kuyruk sallama ve yumuşak etrafa bakınma.
    private func scheduleNextIdleMicroAction() {
        idleLifeTimer?.invalidate()
        let delay = Double.random(in: 1.6...3.4)
        idleLifeTimer = makeTimer(interval: delay, repeats: false) { [weak self] _ in
            guard let self = self, self.state == .idle else { return }
            let roll = Int.random(in: 0..<10)
            if roll < 5 {
                let doubleBlink = Int.random(in: 0..<4) == 0
                self.performBlink(doubleBlink: doubleBlink)
            } else if roll < 8 {
                self.crossBlendToSprite("cat_idle_tail", duration: 0.18)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { [weak self] in
                    guard let self = self, self.state == .idle else { return }
                    self.crossBlendToSprite("cat_idle", duration: 0.22)
                    self.scheduleNextIdleMicroAction()
                }
            } else {
                // Yumuşak dönüşle etrafa bakınma
                withAnimation(.easeInOut(duration: 0.22)) {
                    self.facingDirection *= -1.0
                }
                self.scheduleNextIdleMicroAction()
            }
        }
    }
    
    private func performBlink(doubleBlink: Bool) {
        guard state == .idle else { return }
        previousSpriteName = nil
        transitionBlend = 1.0
        currentSpriteName = "cat_idle_blink"
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { [weak self] in
            guard let self = self, self.state == .idle else { return }
            self.currentSpriteName = "cat_idle"
            if doubleBlink {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.13) { [weak self] in
                    self?.performBlink(doubleBlink: false)
                }
            } else {
                self.scheduleNextIdleMicroAction()
            }
        }
    }
    
    private func scheduleNextLyingMicroAction() {
        idleLifeTimer?.invalidate()
        let delay = Double.random(in: 1.6...3.0)
        idleLifeTimer = makeTimer(interval: delay, repeats: false) { [weak self] _ in
            guard let self = self, self.state == .lyingDown else { return }
            self.crossBlendToSprite("cat_lying_2", duration: 0.24)
            DispatchQueue.main.asyncAfter(deadline: .now() + Double.random(in: 0.8...1.4)) { [weak self] in
                guard let self = self, self.state == .lyingDown else { return }
                self.crossBlendToSprite("cat_lying", duration: 0.26)
                self.scheduleNextLyingMicroAction()
            }
        }
    }
    
    private func startBreathingAnimation(speed: TimeInterval = 2.0, intensity: CGFloat = 0.022) {
        var expanding = true
        breathingTimer = makeTimer(interval: 0.05, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            if expanding {
                self.breatheScale += intensity / CGFloat(speed * 20)
                if self.breatheScale >= 1.0 + intensity { expanding = false }
            } else {
                self.breatheScale -= intensity / CGFloat(speed * 20)
                if self.breatheScale <= 1.0 - intensity { expanding = true }
            }
        }
    }
    
    private func triggerLandingSquash(intensity: CGFloat = 0.10) {
        withAnimation(.easeOut(duration: 0.09)) {
            squashX = 1.0 + intensity
            squashY = 1.0 - intensity
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) { [weak self] in
            withAnimation(.spring(response: 0.36, dampingFraction: 0.48)) {
                self?.squashX = 1.0
                self?.squashY = 1.0
            }
        }
    }
    
    private func stopAnimations() {
        frameTimer?.invalidate()
        actionTimer?.invalidate()
        breathingTimer?.invalidate()
        walkMoveTimer?.invalidate()
        idleLifeTimer?.invalidate()
        
        frameTimer = nil
        actionTimer = nil
        breathingTimer = nil
        walkMoveTimer = nil
        idleLifeTimer = nil
        walkTargetOrigin = nil
        
        vibrationOffset = 0
        playOffsetX = 0
        playBounceOffset = 0
        transitionOffsetY = 0
        tiltDegrees = 0
        breatheScale = 1.0
        squashX = 1.0
        squashY = 1.0
        typingOffset = 0
        shakeOffset = 0
        laptopFlyProgress = 0
        laptopRotation = 0
    }
    
    private func resetBehaviorTimer() {
        lastInteraction = Date()
        nextBehaviorDelay = Double.random(in: 4.5...8.5)
    }
    
    // MARK: - Interactions
    
    private func startPurringTimer() {
        purringStartTime = Date()
        purringCheckTimer?.invalidate()
        purringCheckTimer = makeTimer(interval: 0.5, repeats: true) { [weak self] _ in
            guard let self = self, let start = self.purringStartTime else { return }
            if Date().timeIntervalSince(start) >= 10.0 && self.state == .purring {
                self.transitionToState(.working, duration: 22)
            }
        }
    }
    
    private func stopPurringTimer() {
        purringCheckTimer?.invalidate()
        purringCheckTimer = nil
        purringStartTime = nil
    }
    
    func onTap() {
        lastUserAttention = Date()
        let noOverwhelmedStates: [CatState] = [.angry, .haughty, .rageQuit, .overwhelmed]
        if !noOverwhelmedStates.contains(state) {
            let now = Date()
            clickTimestamps.append(now)
            clickTimestamps = clickTimestamps.filter { now.timeIntervalSince($0) <= 3.0 }
            if clickTimestamps.count >= 5 {
                clickTimestamps.removeAll()
                transitionToState(.overwhelmed, duration: 3.5)
                return
            }
        }
        
        if state == .working { return }
        
        if !noOverwhelmedStates.contains(state) {
            stopPurringTimer()
            if state == .sleeping {
                wakeUpSoftly(into: .idle, duration: 0)
                return
            } else if state != .idle {
                transitionToState(.idle, duration: 0)
            }
            triggerLandingSquash(intensity: 0.09)
            performBlink(doubleBlink: false)
            resetBehaviorTimer()
        }
    }
    
    func onDragStart() {
        lastUserAttention = Date()
        isDragging = true
        transitionToken = UUID()
        if state == .working {
            wasWorkingBeforeDrag = true
            enterRageQuit()
            return
        }
        wasWorkingBeforeDrag = false
        stopPurringTimer()
        stateDurationTimer?.invalidate()
        
        transitionToState(.angry, duration: 0)
        
        dragStartTime = Date()
        dragCheckTimer?.invalidate()
        dragCheckTimer = makeTimer(interval: 0.5, repeats: true) { [weak self] _ in
            guard let self = self, let start = self.dragStartTime else { return }
            if Date().timeIntervalSince(start) >= 4.0 && self.state == .angry {
                self.stopAnimations()
                self.dragCheckTimer?.invalidate()
                self.headTurnDirection = self.lastDragDeltaX >= 0 ? -1.0 : 1.0
                self.state = .haughty
                self.crossBlendToSprite("cat_idle", duration: 0.22)
            }
        }
    }
    
    private func enterRageQuit() {
        stopAnimations()
        stopPurringTimer()
        stateDurationTimer?.invalidate()
        state = .rageQuit
        crossBlendToSprite("cat_idle", duration: 0.14)
        
        laptopFlyProgress = 0
        laptopRotation = 0
        var elapsed: Double = 0
        laptopAnimTimer?.invalidate()
        laptopAnimTimer = makeTimer(interval: 0.02, repeats: true) { [weak self] timer in
            guard let self = self else { timer.invalidate(); return }
            elapsed += 0.02
            let t = min(elapsed / 1.0, 1.0)
            withAnimation(.linear(duration: 0.02)) {
                self.laptopFlyProgress = CGFloat(t)
                self.laptopRotation = t * 720
            }
            if t >= 1.0 { timer.invalidate() }
        }
    }
    
    func onDragPositionUpdate(deltaX: CGFloat) {
        if abs(deltaX) > 5 { lastDragDeltaX = deltaX }
        if state == .haughty {
            let newDir: CGFloat = deltaX >= 0 ? -1.0 : 1.0
            if newDir != headTurnDirection {
                withAnimation(.easeInOut(duration: 0.3)) { headTurnDirection = newDir }
            }
        }
    }
    
    func onDragEnd() {
        isDragging = false
        dragCheckTimer?.invalidate()
        
        if state == .rageQuit {
            stateDurationTimer?.invalidate()
            stateDurationTimer = makeTimer(interval: 2.5, repeats: false) { [weak self] _ in
                guard let self = self, self.state == .rageQuit else { return }
                self.transitionToState(.idle, duration: 0)
            }
            return
        }
        
        transitionToState(.idle, duration: 0)
        triggerLandingSquash(intensity: 0.13)
    }
    
    func onHoverEnter() {
        lastUserAttention = Date()
        isHovering = true
        if state == .idle || state == .walking {
            transitionToState(.purring, duration: 0)
            startPurringTimer()
        } else if state == .sleeping {
            sleepHoverTimer?.invalidate()
            sleepHoverTimer = makeTimer(interval: 3.5, repeats: false) { [weak self] _ in
                guard let self = self else { return }
                if self.state == .sleeping && self.isHovering {
                    self.wakeUpSoftly(into: .purring, duration: 0) { [weak self] in
                        self?.startPurringTimer()
                    }
                }
            }
        }
    }
    
    func onHoverExit() {
        isHovering = false
        sleepHoverTimer?.invalidate()
        
        if state == .purring {
            stopPurringTimer()
            transitionToState(.idle, duration: 0)
        }
    }
}
