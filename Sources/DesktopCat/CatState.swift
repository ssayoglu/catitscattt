import Foundation

/// Kedinin olası durumlarını temsil eden genişletilmiş durum makinesi enum'u.
enum CatState: String, CaseIterable {
    case idle = "idle"
    case walking = "walking"
    case sleeping = "sleeping"
    case angry = "angry"
    case purring = "purring"
    case lyingDown = "lyingDown"
    case grooming = "grooming"
    case playing = "playing"
    case scratching = "scratching"
    case working = "working"
    case overwhelmed = "overwhelmed"
    case haughty = "haughty"
    case rageQuit = "rageQuit"
    
    var spriteFileName: String {
        return spriteFrames.first ?? "cat_idle"
    }
    
    /// Her durum için kare-kare piksel animasyon sprite isimleri.
    var spriteFrames: [String] {
        switch self {
        case .idle:
            return ["cat_idle", "cat_idle_tail", "cat_idle_blink"]
        case .walking:
            return ["cat_walk_1", "cat_walk_2", "cat_walk_3", "cat_walk_4"]
        case .sleeping:
            return ["cat_sleeping", "cat_sleeping_2"]
        case .angry:
            return ["cat_angry", "cat_angry_2"]
        case .purring:
            return ["cat_purring", "cat_purring_2"]
        case .lyingDown:
            return ["cat_lying", "cat_lying_2"]
        case .grooming:
            return ["cat_grooming", "cat_grooming_2"]
        case .playing:
            return ["cat_playing", "cat_playing_2"]
        case .scratching:
            return ["cat_scratch_1", "cat_scratch_2"]
        case .working:
            return ["cat_idle", "cat_idle_tail"]
        case .overwhelmed, .haughty, .rageQuit:
            return ["cat_idle"]
        }
    }
    
    /// Yalnızca uyanıkken yerinde yapılan otonom eylemler (topla oynama, yalanma, uzanma)
    /// Not: Yürüme ayrı kurallarla tetiklenir (mouse 1 dk hareketsizse imlece gitme + günde 1 kez rastgele konum).
    static func randomAwakeAutonomousState() -> CatState {
        let stationary: [CatState] = [.playing, .grooming, .lyingDown]
        return stationary.randomElement() ?? .playing
    }
}
