import OSLog

/// Loads all parts of a page or series and leaves out those that fail. The results keep the order of the parts.
/// Throws the first error if every part fails, or if the server refuses one: half a page must not replace a stored one.
nonisolated func loadEach<Part: Sendable, Value: Sendable>(
    _ parts: [Part],
    load: @escaping @Sendable (Part) async throws -> Value
) async throws -> [Value] {
    let maximumAtOnce = 4
    var results: [Int: Result<Value, any Error>] = [:]

    await withTaskGroup(of: (Int, Result<Value, any Error>).self) { group in
        for (index, part) in parts.enumerated() {
            if index >= maximumAtOnce, let (finished, result) = await group.next() {
                results[finished] = result
            }
            group.addTask {
                do {
                    return (index, .success(try await load(part)))
                } catch {
                    return (index, .failure(error))
                }
            }
        }
        for await (finished, result) in group {
            results[finished] = result
        }
    }
    // A cancelled load says nothing about the parts
    try Task.checkCancellation()

    var values: [Value] = []
    var firstError: (any Error)?
    for index in parts.indices {
        switch results[index] {
        case .success(let value):
            values.append(value)
        case .failure(let error):
            let logger = Logger(subsystem: "com.yonn2222.Zapp", category: "LoadEach")
            logger.error("Could not load a part: \(String(describing: error))")
            if (error as? HTTPClient.StatusError)?.statusCode == 429 { throw error }
            firstError = firstError ?? error
        case nil:
            break
        }
    }
    if values.isEmpty, let firstError {
        throw firstError
    }
    return values
}
