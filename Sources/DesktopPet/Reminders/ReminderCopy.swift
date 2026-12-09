import Foundation

/// 根据当前时段和天气生成提醒文案，语气保持甘雨的秘书式温柔与克制。
enum ReminderCopy {
    enum TimeSlot {
        case earlyMorning, morning, noon, afternoon, evening, night

        static func current(_ date: Date = Date()) -> TimeSlot {
            let hour = Calendar.current.component(.hour, from: date)
            switch hour {
            case 5..<9: return .earlyMorning
            case 9..<11: return .morning
            case 11..<13: return .noon
            case 13..<17: return .afternoon
            case 17..<21: return .evening
            default: return .night
            }
        }
    }

    static func title(for kind: ReminderKind, at date: Date = Date()) -> String {
        let slot = TimeSlot.current(date)
        switch kind {
        case .drink:
            switch slot {
            case .earlyMorning: return "早上好，先喝杯水吧"
            case .morning: return "上午好，记得补水"
            case .noon: return "中午了，喝口水歇一歇"
            case .afternoon: return "午后容易犯困，喝口水吧"
            case .evening: return "傍晚了，记得喝口水"
            case .night: return "夜深了，喝口水吧"
            }
        case .sit:
            switch slot {
            case .earlyMorning: return "早上好，起来活动一下吧"
            case .morning: return "坐了一会儿了，起来走走"
            case .noon: return "午间了，起来放松一下"
            case .afternoon: return "下午了，起来伸展一下吧"
            case .evening: return "坐了一天，起来走动走动"
            case .night: return "夜深了，别久坐"
            }
        }
    }

    static func message(
        for kind: ReminderKind,
        at date: Date = Date(),
        weather: WeatherSnapshot?
    ) -> String {
        if let weather, let weatherLine = weatherMessage(for: kind, weather: weather) {
            return weatherLine
        }
        return timeMessage(for: kind, slot: TimeSlot.current(date))
    }

    // MARK: - 天气

    private static func weatherMessage(for kind: ReminderKind, weather: WeatherSnapshot) -> String? {
        switch kind {
        case .drink:
            if weather.condition == .storm {
                return "外面在打雷，先留在屋里吧。记得喝口水。"
            }
            if weather.condition == .snow {
                return "下雪了，请多穿一件。喝口热水暖暖身子吧。"
            }
            if weather.condition == .rain {
                return "外面在下雨，出门记得带伞。先喝口水吧。"
            }
            if weather.condition == .fog {
                return "今天有雾，路上请小心。先喝口水吧。"
            }
            if weather.isHot {
                return "天气炎热，水分流失得快，请多喝一点。"
            }
            if weather.isCold {
                return "今天很冷，记得添衣。喝口热水暖暖身子吧。"
            }
            if weather.condition == .clear {
                return "今天天气不错，出去走走也好。先喝口水吧。"
            }
            if weather.condition == .cloudy || weather.condition == .overcast {
                return "天色有些沉，记得添件衣服、喝口水。"
            }
            return nil
        case .sit:
            if weather.condition == .storm {
                return "外面在打雷，先在屋里活动一下吧。"
            }
            if weather.condition == .snow || weather.isCold {
                return "天冷，起来活动活动，手脚会暖和一些。"
            }
            if weather.condition == .rain {
                return "雨天路滑，起来活动时请慢一点。"
            }
            if weather.condition == .fog {
                return "今天有雾，起身活动也请小心些。"
            }
            if weather.isHot {
                return "天热，站起来走走，别一直闷着。"
            }
            if weather.condition == .clear {
                return "天气很好，起来活动一下，顺便看看窗外吧。"
            }
            if weather.condition == .cloudy || weather.condition == .overcast {
                return "起来走两步吧，让身体也松一松。"
            }
            return nil
        }
    }

    // MARK: - 时段

    private static func timeMessage(for kind: ReminderKind, slot: TimeSlot) -> String {
        switch kind {
        case .drink:
            switch slot {
            case .earlyMorning: return "天刚亮不久。先喝一杯水，再开始今天的文书吧。"
            case .morning: return "工作是做不完的，先喝口水吧。仙人也要补充水分。"
            case .noon: return "中午了，喝口水，也请稍作休息。"
            case .afternoon: return "午后容易犯困。喝口水，醒一醒神吧。"
            case .evening: return "天色暗下来了。喝口水，别让自己太累。"
            case .night: return "夜深了……喝口水，然后早些休息吧。"
            }
        case .sit:
            switch slot {
            case .earlyMorning: return "早上坐久了容易僵，请起来活动一下吧。"
            case .morning: return "坐了一阵了，起来走两步，伸个懒腰吧。"
            case .noon: return "午间起来活动一下，下午会更有精神。"
            case .afternoon: return "久坐会腰酸背痛，起来活动一下吧。"
            case .evening: return "坐了一天了，起来走动走动吧。"
            case .night: return "夜深了，别一直坐着，活动一下再休息。"
            }
        }
    }
}
