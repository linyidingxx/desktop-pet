import AppKit

@MainActor
final class ConfigStore {
    static let shared = ConfigStore()

    let baseDirectory: URL
    private(set) var config: AppConfig

    var configURL: URL { baseDirectory.appendingPathComponent("config.json") }
    var assetsDirectory: URL { baseDirectory.appendingPathComponent("Assets/ganyu", isDirectory: true) }

    private init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let base = support.appendingPathComponent("DesktopPet", isDirectory: true)
        let assets = base.appendingPathComponent("Assets/ganyu", isDirectory: true)
        try? FileManager.default.createDirectory(at: assets, withIntermediateDirectories: true)

        baseDirectory = base
        config = Self.loadOrCreate(at: base.appendingPathComponent("config.json"))
        Log.app.info("config loaded")
    }

    private static func loadOrCreate(at url: URL) -> AppConfig {
        let fm = FileManager.default
        if fm.fileExists(atPath: url.path) {
            do {
                let data = try Data(contentsOf: url)
                return try JSONDecoder().decode(AppConfig.self, from: data)
            } catch {
                // 不静默丢配置：先备份坏文件再回落默认值
                let backup = url.appendingPathExtension("bak")
                try? fm.removeItem(at: backup)
                try? fm.copyItem(at: url, to: backup)
                Log.app.error("config decode failed, backed up to \(backup.lastPathComponent, privacy: .public)")
                let fallback = AppConfig.makeDefault()
                try? write(fallback, to: url)
                return fallback
            }
        }
        let fresh = AppConfig.makeDefault()
        try? write(fresh, to: url)
        return fresh
    }

    func save(_ newConfig: AppConfig) {
        config = newConfig
        try? Self.write(newConfig, to: configURL)
        NotificationCenter.default.post(name: .desktopPetConfigChanged, object: nil)
        Log.app.info("config saved")
    }

    private static func write(_ config: AppConfig, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(config)
        try data.write(to: url, options: [.atomic])
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}

// 宠物位置等状态见 StateStore.swift
