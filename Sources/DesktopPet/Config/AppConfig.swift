import Foundation

struct AppConfig: Codable {
    // —— 健康提醒 ——
    var drinkIntervalMinutes: Int = 60
    var sitIntervalMinutes: Int = 50
    var snoozeMinutes: Int = 5
    var bubbleAutoDismissSeconds: Int = 15
    var soundEnabled: Bool = true
    var dailyWaterGoal: Int = 8

    // —— 提醒个性化 ——
    var weatherEnabled: Bool = true
    var weatherCity: String = ""

    // —— 外观 ——
    var petScale: Double = 1.0
    var petBreathing: Bool = true

    // —— 互动 ——
    var idleChatterEnabled: Bool = true
    var chatterMinMinutes: Int = 4
    var chatterMaxMinutes: Int = 9
    var sadAfterMinutes: Int = 30

    init() {}

    /// 容错解码：新版本增加的字段在旧配置文件里缺失时使用默认值，
    /// 避免解码失败导致已有配置丢失（旧版本残留的字段会被忽略）。
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = AppConfig()
        drinkIntervalMinutes = try container.decodeIfPresent(Int.self, forKey: .drinkIntervalMinutes) ?? defaults.drinkIntervalMinutes
        sitIntervalMinutes = try container.decodeIfPresent(Int.self, forKey: .sitIntervalMinutes) ?? defaults.sitIntervalMinutes
        snoozeMinutes = try container.decodeIfPresent(Int.self, forKey: .snoozeMinutes) ?? defaults.snoozeMinutes
        bubbleAutoDismissSeconds = try container.decodeIfPresent(Int.self, forKey: .bubbleAutoDismissSeconds) ?? defaults.bubbleAutoDismissSeconds
        soundEnabled = try container.decodeIfPresent(Bool.self, forKey: .soundEnabled) ?? defaults.soundEnabled
        dailyWaterGoal = try container.decodeIfPresent(Int.self, forKey: .dailyWaterGoal) ?? defaults.dailyWaterGoal
        weatherEnabled = try container.decodeIfPresent(Bool.self, forKey: .weatherEnabled) ?? defaults.weatherEnabled
        weatherCity = try container.decodeIfPresent(String.self, forKey: .weatherCity) ?? defaults.weatherCity
        petScale = try container.decodeIfPresent(Double.self, forKey: .petScale) ?? defaults.petScale
        petBreathing = try container.decodeIfPresent(Bool.self, forKey: .petBreathing) ?? defaults.petBreathing
        idleChatterEnabled = try container.decodeIfPresent(Bool.self, forKey: .idleChatterEnabled) ?? defaults.idleChatterEnabled
        chatterMinMinutes = try container.decodeIfPresent(Int.self, forKey: .chatterMinMinutes) ?? defaults.chatterMinMinutes
        chatterMaxMinutes = try container.decodeIfPresent(Int.self, forKey: .chatterMaxMinutes) ?? defaults.chatterMaxMinutes
        sadAfterMinutes = try container.decodeIfPresent(Int.self, forKey: .sadAfterMinutes) ?? defaults.sadAfterMinutes
    }

    static func makeDefault() -> AppConfig {
        AppConfig()
    }
}

extension Notification.Name {
    static let desktopPetConfigChanged = Notification.Name("DesktopPetConfigChanged")
}
