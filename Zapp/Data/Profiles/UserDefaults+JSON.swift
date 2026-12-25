import Foundation
import OSLog

private let logger = Logger(subsystem: "com.yonn2222.Zapp", category: "Storage")

extension UserDefaults {
    /// Nil if nothing is stored or it can not be read. Then a copy is kept, because the next change writes over it.
    func loadJSON<Value: Decodable>(forKey key: String) -> Value? {
        guard let data = data(forKey: key) else { return nil }
        do {
            return try JSONDecoder().decode(Value.self, from: data)
        } catch {
            logger.error("Could not read \(key): \(String(describing: error))")
            set(data, forKey: key + ".unreadable")
            return nil
        }
    }

    func saveJSON(_ value: some Encodable, forKey key: String) {
        do {
            set(try JSONEncoder().encode(value), forKey: key)
        } catch {
            logger.error("Could not save \(key): \(String(describing: error))")
        }
    }
}
