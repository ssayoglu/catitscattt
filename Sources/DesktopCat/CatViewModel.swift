import Foundation
import Combine
import AppKit
import SwiftUI

/// Kedinin durum yönetimini, zamanlayıcıları ve davranış geçişlerini kontrol eden ViewModel.
final class CatViewModel: ObservableObject {
    
    @Published var state: CatState = .idle
    @Published var isDragging: Bool = false
    @Published var isHovering: Bool = false
    
    @Published var vibrationOffset: CGFloat = 0
    @Published var playBounceOffset: CGFloat = 0
    @Published var breatheScale: CGFloat = 1.0
    @Published var typingOffset: CGFloat = 0
    @Published var shakeOffset: CGFloat = 0
    @Published var headTurnDirection: CGFloat = 1.0
    @Published var laptopFlyProgress: CGFloat = 0
    @Published var laptopRotation: Double = 0
    
    private var behaviorTimer: Timer?
    private var stateDurationTimer: Timer?
    private var actionTimer: Timer?
    private var breathingTimer: Timer?
    
    private var lastInteraction: Date = Date()
    private var nextBehaviorDelay: TimeInterval = Double.random(in: 8...15) // Daha aktif olması için süre düşürüldü
    private var bounceDirection: CGFloat = 1.0
    
    private var purringStartTime: Date? = nil
    private var purringCheckTimer: Timer? = nil
    private var clickTimestamps: [Date] = []
    
    private var dragStartTime: Date? = nil
    private var dragCheckTimer: Timer? = nil
    private var wasWorkingBeforeDrag: Bool = false
    private var laptopAnimTimer: Timer? = nil
    private var lastDragDeltaX: CGFloat = 0
    
    private var sleepHoverTimer: Timer? = nil // Uyurken uyandırma timer'ı
    
    init() {
        startBehaviorTimer()
    }
    
    deinit {
        behaviorTimer?.invalidate()
        stateDurationTimer?.invalidate()
        actionTimer?.invalidate()
        breathingTimer?.invalidate()
        purringCheckTimer?.invalidate()
        dragCheckTimer?.invalidate()
        laptopAnimTimer?.invalidate()
        sleepHoverTimer?.invalidate()
    }
    
    // MARK: - Behavior Timer
    
    private func startBehaviorTimer() {
        behaviorTimer?.invalidate()
        lastInteraction = Date()
        nextBehaviorDelay = Double.random(in: 8...15)
        
        behaviorTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            let elapsed = Date().timeIntervalSince(self.lastInteraction)
            
            DispatchQueue.main.async {
                if self.state == .working && elapsed > 20 {
                    // Çalışırken 20 sn kod yazar, sonra uyanık duruma döner veya yatar
                    self.transitionToState(.idle, duration: 0)
                } else if self.state == .idle {
                    if elapsed > 60 {
                        // 1 dk boyunca üzerine gelinmediyse kesinlikle uyur
                        self.transitionToState(.sleeping, duration: Double.random(in: 60...120))
                    } else if elapsed > self.nextBehaviorDelay {
                        // 8-15 sn arasında ara sıra patilerini gerer, topla oynar
                        let randomState = CatState.randomAwakeAutonomousState()
                        self.transitionToState(randomState, duration: Double.random(in: 8...15))
                    }
                }
            }
        }
    }
    
    private func transitionToState(_ newState: CatState, duration: TimeInterval) {
        stopAnimations()
        purringCheckTimer?.invalidate()
        
        withAnimation(.easeInOut(duration: 0.5)) { self.state = newState }
        startAnimationForState(newState)
        
        stateDurationTimer?.invalidate()
        if duration > 0 {
            stateDurationTimer = Timer.scheduledTimer(withTimeInterval: duration, repeats: false) { [weak self] _ in
                guard let self = self else { return }
                DispatchQueue.main.async {
                    if self.state == newState {
                        self.stopAnimations()
                        withAnimation(.easeInOut(duration: 0.5)) { self.state = .idle }
                        self.resetBehaviorTimer()
                    }
                }
            }
        } else {
            resetBehaviorTimer()
        }
    }
    
    // MARK: - Animations
    
    private func startAnimationForState(_ state: CatState) {
        actionTimer?.invalidate()
        breathingTimer?.invalidate()
        
        switch state {
        case .purring, .grooming:
            actionTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
                DispatchQueue.main.async { self?.vibrationOffset = CGFloat.random(in: -1.5...1.5) }
            }
        case .playing:
            actionTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
                guard let self = self else { return }
                DispatchQueue.main.async {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.4)) {
                        self.bounceDirection *= -1
                        self.playBounceOffset = self.bounceDirection * CGFloat.random(in: 5...12)
                    }
                }
            }
        case .sleeping:
            startBreathingAnimation()
        case .lyingDown:
            startBreathingAnimation(speed: 3.0, intensity: 0.02)
        case .working:
            actionTimer = Timer.scheduledTimer(withTimeInterval: 0.12, repeats: true) { [weak self] _ in
                DispatchQueue.main.async {
                    withAnimation(.easeInOut(duration: 0.1)) {
                        self?.typingOffset = CGFloat.random(in: -1.2...1.2)
                    }
                }
            }
        case .overwhelmed:
            var dir: CGFloat = 1.0
            actionTimer = Timer.scheduledTimer(withTimeInterval: 0.06, repeats: true) { [weak self] _ in
                DispatchQueue.main.async {
                    dir *= -1
                    self?.shakeOffset = dir * CGFloat.random(in: 2.5...4.0)
                }
            }
        default:
            break
        }
    }
    
    private func startBreathingAnimation(speed: TimeInterval = 2.0, intensity: CGFloat = 0.03) {
        var expanding = true
        breathingTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            DispatchQueue.main.async {
                if expanding {
                    self.breatheScale += intensity / CGFloat(speed * 20)
                    if self.breatheScale >= 1.0 + intensity { expanding = false }
                } else {
                    self.breatheScale -= intensity / CGFloat(speed * 20)
                    if self.breatheScale <= 1.0 - intensity { expanding = true }
                }
            }
        }
    }
    
    private func stopAnimations() {
        actionTimer?.invalidate()
        breathingTimer?.invalidate()
        actionTimer = nil
        breathingTimer = nil
        
        vibrationOffset = 0
        playBounceOffset = 0
        breatheScale = 1.0
        typingOffset = 0
        shakeOffset = 0
        laptopFlyProgress = 0
        laptopRotation = 0
    }
    
    private func resetBehaviorTimer() {
        lastInteraction = Date()
        nextBehaviorDelay = Double.random(in: 8...15)
    }
    
    // MARK: - Interactions
    
    private func startPurringTimer() {
        purringStartTime = Date()
        purringCheckTimer?.invalidate()
        purringCheckTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self = self, let start = self.purringStartTime else { return }
            if Date().timeIntervalSince(start) >= 10.0 && self.state == .purring {
                DispatchQueue.main.async {
                    self.transitionToState(.working, duration: 20) // 20 sn çalışır (eskiden süresiz veya 60sn idi)
                }
            }
        }
    }
    
    private func stopPurringTimer() {
        purringCheckTimer?.invalidate()
        purringCheckTimer = nil
        purringStartTime = nil
    }
    
    func onTap() {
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
        
        if !noOverwhelmedStates.contains(state) && state != .idle {
            stopAnimations()
            stopPurringTimer()
            stateDurationTimer?.invalidate()
            withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) { state = .idle }
            resetBehaviorTimer()
        }
    }
    
    func onDragStart() {
        isDragging = true
        if state == .working {
            wasWorkingBeforeDrag = true
            enterRageQuit()
            return
        }
        wasWorkingBeforeDrag = false
        stopAnimations()
        stopPurringTimer()
        stateDurationTimer?.invalidate()
        
        withAnimation(.easeInOut(duration: 0.15)) { state = .angry }
        
        dragStartTime = Date()
        dragCheckTimer?.invalidate()
        dragCheckTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self = self, let start = self.dragStartTime else { return }
            if Date().timeIntervalSince(start) >= 4.0 && self.state == .angry {
                DispatchQueue.main.async {
                    self.stopAnimations()
                    self.dragCheckTimer?.invalidate()
                    self.headTurnDirection = self.lastDragDeltaX >= 0 ? -1.0 : 1.0
                    withAnimation(.easeInOut(duration: 0.3)) { self.state = .haughty }
                }
            }
        }
    }
    
    private func enterRageQuit() {
        stopAnimations()
        stopPurringTimer()
        stateDurationTimer?.invalidate()
        withAnimation(.easeInOut(duration: 0.2)) { state = .rageQuit }
        
        laptopFlyProgress = 0
        laptopRotation = 0
        var elapsed: Double = 0
        laptopAnimTimer?.invalidate()
        laptopAnimTimer = Timer.scheduledTimer(withTimeInterval: 0.02, repeats: true) { [weak self] timer in
            guard let self = self else { timer.invalidate(); return }
            elapsed += 0.02
            let t = min(elapsed / 1.0, 1.0)
            DispatchQueue.main.async {
                withAnimation(.linear(duration: 0.02)) {
                    self.laptopFlyProgress = CGFloat(t)
                    self.laptopRotation = t * 720
                }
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
            stateDurationTimer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: false) { [weak self] _ in
                DispatchQueue.main.async {
                    guard let self = self, self.state == .rageQuit else { return }
                    self.stopAnimations()
                    withAnimation(.easeInOut(duration: 0.4)) { self.state = .idle }
                    self.resetBehaviorTimer()
                }
            }
            return
        }
        
        stopAnimations()
        withAnimation(.easeInOut(duration: 0.3)) { state = .idle }
        resetBehaviorTimer()
    }
    
    func onHoverEnter() {
        isHovering = true
        if state == .idle {
            withAnimation(.easeInOut(duration: 0.3)) { state = .purring }
            startAnimationForState(.purring)
            startPurringTimer()
        } else if state == .sleeping {
            // Uyurken fare ile üzerinde kalınca (5 saniye) uyandır
            sleepHoverTimer?.invalidate()
            sleepHoverTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: false) { [weak self] _ in
                DispatchQueue.main.async {
                    if self?.state == .sleeping && self?.isHovering == true {
                        self?.stopAnimations()
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) { self?.state = .purring }
                        self?.startAnimationForState(.purring)
                        self?.startPurringTimer()
                        self?.resetBehaviorTimer()
                    }
                }
            }
        }
    }
    
    func onHoverExit() {
        isHovering = false
        sleepHoverTimer?.invalidate() // Hover kalkınca uyanma zamanlayıcısını iptal et
        
        if state == .purring {
            stopAnimations()
            stopPurringTimer()
            withAnimation(.easeInOut(duration: 0.3)) { state = .idle }
            resetBehaviorTimer()
        }
    }
}
