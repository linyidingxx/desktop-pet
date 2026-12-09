import AppKit
import Foundation

enum WeatherCondition: String {
    case clear, cloudy, overcast, fog, rain, snow, storm, unknown

    var displayName: String {
        switch self {
        case .clear: return "晴"
        case .cloudy: return "多云"
        case .overcast: return "阴"
        case .fog: return "有雾"
        case .rain: return "有雨"
        case .snow: return "有雪"
        case .storm: return "雷雨"
        case .unknown: return "天气不明"
        }
    }
}

struct WeatherSnapshot {
    let condition: WeatherCondition
    let temperature: Double
    let feelsLike: Double
    let area: String?
    let fetchedAt: Date

    var isHot: Bool { feelsLike >= 30 }
    var isCold: Bool { feelsLike <= 5 }

    var summary: String {
        var parts: [String] = [condition.displayName, "\(Int(feelsLike.rounded()))°C"]
        if let area, !area.isEmpty {
            parts.append(area)
        }
        return parts.joined(separator: " · ")
    }
}

/// 通过 wttr.in 查当前天气（无需 API Key）。
/// 位置优先用配置里的城市，留空则用 ipwho.is 按 IP 粗定位。
@MainActor
final class WeatherService {
    private let store: ConfigStore
    private(set) var snapshot: WeatherSnapshot?
    private var lastAttempt: Date?
    private var isFetching = false
    private var refreshTimer: Timer?
    private var wakeObserver: NSObjectProtocol?
    private var resolvedCity: String?
    private let session: URLSession

    /// 天气更新后回调（刷新菜单等）
    var onChange: (() -> Void)?

    init(store: ConfigStore) {
        self.store = store
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 12
        config.timeoutIntervalForResource = 20
        session = URLSession(configuration: config)
    }

    var isEnabled: Bool { store.config.weatherEnabled }

    var summary: String? {
        guard isEnabled, let snapshot else { return nil }
        return snapshot.summary
    }

    func start() {
        observeWake()
        scheduleRefreshTimer()
        refreshIfNeeded(force: true)
    }

    /// 设置变化后调用：城市改了要立刻重新查，关闭则清空
    func updateConfig() {
        guard isEnabled else {
            snapshot = nil
            resolvedCity = nil
            onChange?()
            return
        }
        refreshIfNeeded(force: true)
    }

    func refreshIfNeeded(force: Bool = false) {
        guard isEnabled, !isFetching else { return }
        if !force, let lastAttempt, Date().timeIntervalSince(lastAttempt) < 20 * 60 {
            return
        }
        isFetching = true
        lastAttempt = Date()
        Task { await fetch() }
    }

    // MARK: - 网络

    private func fetch() async {
        defer { isFetching = false }

        do {
            let city = await resolveCity()
            guard let url = weatherURL(city: city) else { return }
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                Log.app.info("weather fetch failed: bad response")
                return
            }
            let decoded = try JSONDecoder().decode(WTTRResponse.self, from: data)
            guard let current = decoded.current_condition.first else { return }

            let description = current.weatherDesc?.first?.value ?? ""
            let code = Int(current.weatherCode ?? "")
            let temperature = Double(current.temp_C) ?? 0
            let feelsLike = Double(current.FeelsLikeC ?? current.temp_C) ?? temperature
            let area = decoded.nearest_area?.first?.areaName?.first?.value ?? city

            snapshot = WeatherSnapshot(
                condition: Self.classify(code: code, description: description),
                temperature: temperature,
                feelsLike: feelsLike,
                area: area,
                fetchedAt: Date()
            )
            Log.app.info("weather updated: \(self.snapshot?.condition.rawValue ?? "unknown", privacy: .public) \(temperature, privacy: .public)°C")
            onChange?()
        } catch {
            // 网络不可用时静默回落为「只看时间」的提醒
            Log.app.info("weather fetch failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func resolveCity() async -> String? {
        let configured = store.config.weatherCity.trimmingCharacters(in: .whitespacesAndNewlines)
        if !configured.isEmpty {
            return configured
        }
        if let resolvedCity {
            return resolvedCity
        }
        guard let url = URL(string: "https://ipwho.is/") else { return nil }
        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            let decoded = try JSONDecoder().decode(IPWhoResponse.self, from: data)
            guard decoded.success != false, let city = decoded.city, !city.isEmpty else { return nil }
            resolvedCity = city
            return city
        } catch {
            return nil
        }
    }

    private func weatherURL(city: String?) -> URL? {
        if let city, !city.isEmpty,
           let encoded = city.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) {
            return URL(string: "https://wttr.in/\(encoded)?format=j1&lang=zh")
        }
        return URL(string: "https://wttr.in/?format=j1&lang=zh")
    }

    // MARK: - 分类

    private static func classify(code: Int?, description: String) -> WeatherCondition {
        let text = description.lowercased()
        if text.contains("thunder") { return .storm }
        if text.contains("blizzard") || text.contains("snow") || text.contains("sleet") || text.contains("ice") {
            return .snow
        }
        if text.contains("drizzle") || text.contains("rain") || text.contains("shower") {
            return .rain
        }
        if text.contains("fog") || text.contains("mist") || text.contains("haze") || text.contains("smoke") {
            return .fog
        }
        if text.contains("overcast") { return .overcast }
        if text.contains("cloud") || text.contains("partly") { return .cloudy }
        if text.contains("sunny") || text.contains("clear") { return .clear }

        switch code ?? -1 {
        case 113:
            return .clear
        case 116:
            return .cloudy
        case 119, 122:
            return .overcast
        case 143, 146, 149, 248, 260:
            return .fog
        case 200, 386, 389, 392, 395:
            return .storm
        case 179, 227, 230, 323, 326, 329, 332, 335, 338, 350, 362, 365, 368, 371, 374, 377:
            return .snow
        case 176, 185, 263, 266, 281, 284, 293, 296, 299, 302, 305, 308, 311, 314, 353, 356, 359:
            return .rain
        default:
            return .unknown
        }
    }

    // MARK: - 生命周期

    private func scheduleRefreshTimer() {
        refreshTimer?.invalidate()
        let timer = Timer(timeInterval: 30 * 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshIfNeeded(force: true) }
        }
        RunLoop.main.add(timer, forMode: .common)
        refreshTimer = timer
    }

    private func observeWake() {
        guard wakeObserver == nil else { return }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refreshIfNeeded(force: true) }
        }
    }

    // MARK: - JSON

    private struct WTTRResponse: Decodable {
        struct Condition: Decodable {
            let temp_C: String
            let FeelsLikeC: String?
            let weatherCode: String?
            let weatherDesc: [Value]?
        }
        struct Value: Decodable { let value: String }
        struct Area: Decodable { let areaName: [Value]? }
        let current_condition: [Condition]
        let nearest_area: [Area]?
    }

    private struct IPWhoResponse: Decodable {
        let success: Bool?
        let city: String?
    }
}
