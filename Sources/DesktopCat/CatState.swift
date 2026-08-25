import Foundation

/// Kedinin olası durumlarını temsil eden genişletilmiş durum makinesi enum'u.
enum CatState: String, CaseIterable {
    case idle = "idle"
    case sleeping = "sleeping"
    case angry = "angry"
    case purring = "purring"
    case lyingDown = "lyingDown"
    case grooming = "grooming"
    case playing = "playing"
    case working = "working"
    case overwhelmed = "overwhelmed"
    case haughty = "haughty"
    case rageQuit = "rageQuit"
    
    var spriteFileName: String {
        switch self {
        case .idle: return "cat_idle"
        case .sleeping: return "cat_sleeping"
        case .angry: return "cat_angry"
        case .purring: return "cat_purring"
        case .lyingDown: return "cat_lying"
        case .grooming: return "cat_grooming"
        case .playing: return "cat_playing"
        case .working, .overwhelmed, .haughty, .rageQuit: return "cat_idle"
        }
    }
    
    // Yalnızca uyanıkken yapılan otonom eylemler (topla oynama, yalanma, yatma)
    static var awakeAutonomousStates: [CatState] {
        return [.lyingDown, .grooming, .playing]
    }
    
    static func randomAwakeAutonomousState() -> CatState {
        return awakeAutonomousStates.randomElement() ?? .playing
    }
}
