import os

enum Log {
    static let app = Logger(subsystem: "com.bayashi.desktop-pet", category: "app")
    static let reminders = Logger(subsystem: "com.bayashi.desktop-pet", category: "reminders")
}
