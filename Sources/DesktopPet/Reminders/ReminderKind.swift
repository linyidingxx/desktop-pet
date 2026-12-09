import AppKit

enum ReminderKind: String, CaseIterable {
    case drink
    case sit

    var title: String {
        switch self {
        case .drink: return "甘雨提醒你喝水"
        case .sit: return "该起来活动一下了"
        }
    }

    var message: String {
        switch self {
        case .drink: return "工作是做不完的，先喝口水吧。仙人也要补充水分的。"
        case .sit: return "久坐会腰酸背痛的，站起来走两步、伸个懒腰吧。"
        }
    }

    /// 主按钮文案：确认自己已经照做
    var confirmButtonTitle: String {
        switch self {
        case .drink: return "我喝啦"
        case .sit: return "活动过了"
        }
    }

    var soundName: String {
        switch self {
        case .drink: return "Bottle"
        case .sit: return "Glass"
        }
    }
}
