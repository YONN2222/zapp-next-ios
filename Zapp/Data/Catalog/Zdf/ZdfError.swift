import OSLog

nonisolated struct ZdfError: Error {
    let message: String

    init(_ message: String) {
        self.message = message
    }
}

nonisolated let zdfLog = Logger(subsystem: "com.yonn2222.Zapp", category: "ZdfSource")
