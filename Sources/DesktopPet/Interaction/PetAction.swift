import Foundation

/// 右键环绕菜单里的动作。
/// 数组顺序即环绕菜单从正上方开始顺时针的排列顺序。
enum PetAction: String, CaseIterable, Identifiable {
    case jump, walk, stretch, cry

    var id: String { rawValue }

    var title: String {
        switch self {
        case .jump: return "跳一跳"
        case .walk: return "走两步"
        case .stretch: return "伸懒腰"
        case .cry: return "哭一下"
        }
    }

    var emoji: String {
        switch self {
        case .jump: return "🤸"
        case .walk: return "🚶"
        case .stretch: return "🙆"
        case .cry: return "😢"
        }
    }
}
