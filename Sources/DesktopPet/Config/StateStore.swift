import AppKit

/// 非敏感状态（宠物位置、喝水记录、下次提醒时间）。
/// 用 Application Support 下的 state.json，避免无 bundle 运行（swift run）时
/// UserDefaults 域解析不到的问题。
private struct AppState: Codable {
    var petOrigin: [Double]?
    var drinkDays: [String: Int]?
    var nextDrinkFire: Double?
    var nextSitFire: Double?
}

@MainActor
final class StateStore {
    private let url: URL
    private var state: AppState

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    init(baseDirectory: URL) {
        url = baseDirectory.appendingPathComponent("state.json")
        if let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode(AppState.self, from: data) {
            state = decoded
        } else {
            state = AppState()
        }
    }

    // MARK: - 宠物位置

    var petOrigin: NSPoint? {
        guard let arr = state.petOrigin, arr.count == 2 else { return nil }
        return NSPoint(x: arr[0], y: arr[1])
    }

    func setPetOrigin(_ point: NSPoint) {
        state.petOrigin = [point.x, point.y]
        persist()
    }

    // MARK: - 喝水记录

    /// "yyyy-MM-dd" -> 当天喝了几杯
    private var drinkDays: [String: Int] { state.drinkDays ?? [:] }

    func drinkCountToday() -> Int {
        drinkDays[dayKey(Date())] ?? 0
    }

    func weeklyDrinkCount() -> Int {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        var total = 0
        for offset in 0..<7 {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { continue }
            total += drinkDays[dayKey(day)] ?? 0
        }
        return total
    }

    /// 记录一杯水，返回今天已喝的总杯数。
    @discardableResult
    func recordDrink() -> Int {
        var days = drinkDays
        let key = dayKey(Date())
        let count = (days[key] ?? 0) + 1
        days[key] = count

        // 只保留最近 60 天，避免文件无限增长
        if days.count > 60 {
            let calendar = Calendar.current
            guard let cutoffDate = calendar.date(byAdding: .day, value: -60, to: Date()) else {
                state.drinkDays = days
                persist()
                return count
            }
            let cutoff = dayKey(cutoffDate)
            days = days.filter { $0.key >= cutoff }
        }

        state.drinkDays = days
        persist()
        return count
    }

    // MARK: - 提醒时间（持久化，重启/睡眠后不丢）

    func nextFireDate(for kind: ReminderKind) -> Date? {
        let value: Double?
        switch kind {
        case .drink: value = state.nextDrinkFire
        case .sit: value = state.nextSitFire
        }
        return value.map { Date(timeIntervalSince1970: $0) }
    }

    func setNextFireDate(_ date: Date, for kind: ReminderKind) {
        switch kind {
        case .drink: state.nextDrinkFire = date.timeIntervalSince1970
        case .sit: state.nextSitFire = date.timeIntervalSince1970
        }
        persist()
    }

    // MARK: - 私有

    private func dayKey(_ date: Date) -> String {
        Self.dayFormatter.string(from: date)
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(state) else { return }
        try? data.write(to: url, options: [.atomic])
    }
}
