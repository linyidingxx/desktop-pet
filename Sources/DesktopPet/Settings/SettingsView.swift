import SwiftUI

struct SettingsView: View {
    let store: ConfigStore
    var onClose: (() -> Void)?

    @State private var drinkMinutes = 60
    @State private var sitMinutes = 50
    @State private var snoozeMinutes = 5
    @State private var soundEnabled = true
    @State private var dailyWaterGoal = 8
    @State private var weatherEnabled = true
    @State private var weatherCity = ""
    @State private var petScale = 1.0
    @State private var petBreathing = true
    @State private var idleChatterEnabled = true
    @State private var sadAfterMinutes = 30
    @State private var savedTip: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Form {
                Section("健康提醒") {
                    Stepper("喝水提醒：每 \(drinkMinutes) 分钟", value: $drinkMinutes, in: 5...240, step: 5)
                    Stepper("久坐提醒：每 \(sitMinutes) 分钟", value: $sitMinutes, in: 5...240, step: 5)
                    Stepper("稍后提醒：\(snoozeMinutes) 分钟后", value: $snoozeMinutes, in: 1...60)
                    Stepper("每日喝水目标：\(dailyWaterGoal) 杯", value: $dailyWaterGoal, in: 1...20)
                    Toggle("提醒声音", isOn: $soundEnabled)
                    Text("提醒按真实时间计时，退出重开或睡眠唤醒后会接着上次的进度。")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Section("提醒个性化") {
                    Toggle("根据时间与天气定制提醒", isOn: $weatherEnabled)
                    TextField("天气城市（留空自动定位）", text: $weatherCity)
                        .textFieldStyle(.roundedBorder)
                    Text("开启后会联网查询天气（wttr.in）；留空时按 IP 粗略定位。")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Section("互动") {
                    Toggle("随机台词泡泡", isOn: $idleChatterEnabled)
                    Stepper("多久不理她会难过：\(sadAfterMinutes) 分钟", value: $sadAfterMinutes, in: 5...180, step: 5)
                    Text("单击宠物说台词，右键可以选择动作")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Section("外观") {
                    HStack {
                        Text("宠物大小")
                        Slider(value: $petScale, in: 0.5...2.0, step: 0.1)
                        Text(String(format: "%.1fx", petScale))
                            .monospacedDigit()
                            .frame(width: 44, alignment: .trailing)
                    }
                    Toggle("呼吸浮动动画", isOn: $petBreathing)
                    Text("调整大小后重启应用生效")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .formStyle(.grouped)

            Divider()

            HStack {
                if let savedTip {
                    Text(savedTip)
                        .font(.caption)
                        .foregroundColor(.green)
                }
                Spacer()
                Button("打开配置文件位置") {
                    NSWorkspace.shared.activateFileViewerSelecting([store.configURL])
                }
                Button("保存") {
                    save()
                }
                .keyboardShortcut("s", modifiers: .command)
                .buttonStyle(.borderedProminent)
            }
            .padding(12)
        }
        .frame(width: 480, height: 820)
        .onAppear(perform: loadFromStore)
    }

    private func loadFromStore() {
        let config = store.config
        drinkMinutes = config.drinkIntervalMinutes
        sitMinutes = config.sitIntervalMinutes
        snoozeMinutes = config.snoozeMinutes
        soundEnabled = config.soundEnabled
        dailyWaterGoal = config.dailyWaterGoal
        weatherEnabled = config.weatherEnabled
        weatherCity = config.weatherCity
        petScale = config.petScale
        petBreathing = config.petBreathing
        idleChatterEnabled = config.idleChatterEnabled
        sadAfterMinutes = config.sadAfterMinutes
    }

    private func save() {
        var config = store.config
        config.drinkIntervalMinutes = drinkMinutes
        config.sitIntervalMinutes = sitMinutes
        config.snoozeMinutes = snoozeMinutes
        config.soundEnabled = soundEnabled
        config.dailyWaterGoal = dailyWaterGoal
        config.weatherEnabled = weatherEnabled
        config.weatherCity = weatherCity.trimmingCharacters(in: .whitespacesAndNewlines)
        config.petScale = petScale
        config.petBreathing = petBreathing
        config.idleChatterEnabled = idleChatterEnabled
        config.sadAfterMinutes = sadAfterMinutes
        store.save(config)
        savedTip = "已保存 ✓"
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            savedTip = nil
        }
    }
}
