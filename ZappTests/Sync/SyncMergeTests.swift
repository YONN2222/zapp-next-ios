import Foundation
import Testing
@testable import Zapp

/// The examples are the same as in the tests of the Android app.
@MainActor
struct SyncMergeTests {
    private typealias Object = [String: JSONValue]

    private func cases(_ key: String, of fixture: String) throws -> [Object] {
        let file = try JSONValue(data: Fixture.data(fixture))
        guard case .list(let cases)? = file.asObject?[key] else { throw CocoaError(.fileReadCorruptFile) }
        #expect(!cases.isEmpty)
        return cases.compactMap(\.asObject)
    }

    private func list(_ json: JSONValue?) -> [JSONValue] {
        if case .list(let list)? = json { list } else { [] }
    }

    private func texts(_ json: JSONValue?) -> [String: String] {
        json?.asObject?.compactMapValues(\.asText) ?? [:]
    }

    /// - Parameter profiles: Only this part of a file.
    private func file(_ profiles: JSONValue?) throws -> SyncFile {
        let file: Object = ["format": .text("zapp-sync"), "version": .whole(1), "profiles": profiles ?? .object([:])]
        return try SyncFile(data: JSONEncoder().encode(file))
    }

    private func profile(_ lists: JSONValue?) throws -> SyncProfile {
        try file(.object(["P": lists ?? .object([:])])).profiles["P"] ?? [:]
    }

    private func localProfile(_ json: JSONValue?) throws -> LocalProfile {
        let json = try #require(json?.asObject)
        return LocalProfile(
            id: try #require(json["id"]?.asText), name: try #require(json["name"]?.asText), isKids: try #require(json["isKids"]?.asFlag),
            isEmpty: try #require(json["isEmpty"]?.asFlag), hasLocalData: json["hasLocalData"]?.asFlag ?? false
        )
    }

    private func orders(of files: [SyncFile]) -> [[SyncFile]] {
        if files.count < 2 { return [files] }
        return files.indices.flatMap { index in
            var rest = files
            let first = rest.remove(at: index)
            return orders(of: rest).map { [first] + $0 }
        }
    }

    private func merged(_ files: [SyncFile]) -> SyncFile {
        files.dropFirst().reduce(files[0]) { $0.merged(with: $1) }
    }

    @Test func everyOrderOfTheDevicesGivesTheExpectedFile() throws {
        for example in try cases("cases", of: "merge") {
            let name = Comment(rawValue: example["name"]?.asText ?? "")
            let devices = try list(example["devices"]).map(file)
            let expected = try file(example["expected"])

            for order in orders(of: devices) { #expect(merged(order) == expected, name) }
            // Two devices can have merged the same things before they meet a third one
            let (first, second, last) = (devices[0], devices[1], devices[devices.count - 1])
            #expect(merged([merged([first, second]), last]) == merged([first, merged([second, last])]), name)
            // And merging or writing it once more changes nothing
            for device in devices { #expect(merged([expected, device]) == expected, name) }
            #expect(try SyncFile(data: expected.data()) == expected, name)
        }
    }

    @Test func profilesWithTheSameNameBelongTogether() throws {
        for example in try cases("links", of: "first-time") {
            var newIds = 0
            let links = SyncLinks.find(
                for: try list(example["profiles"]).map(localProfile), known: texts(example["links"]),
                onlyHere: Set(list(example["onlyHere"]).compactMap(\.asText)),
                deletedHere: Set(list(example["deletedHere"]).compactMap(\.asText)), in: try file(example["file"])
            ) {
                newIds += 1
                return "new\(newIds)"
            }
            #expect(links == texts(example["expected"]), Comment(rawValue: example["name"]?.asText ?? ""))
        }
    }

    @Test func onlyTheUnusedProfileOfANewDeviceMakesRoom() throws {
        for example in try cases("choices", of: "first-time") {
            let choices = SyncLinks.choices(
                for: try localProfile(example["openProfile"]), links: texts(example["links"]), in: try file(example["file"])
            )
            #expect(choices == list(example["expected"]).compactMap(\.asText), Comment(rawValue: example["name"]?.asText ?? ""))
        }
        for example in try cases("unused", of: "first-time") {
            let isUnused = try localProfile(example["profile"]).isUnused
            #expect(isUnused == example["expected"]?.asFlag, Comment(rawValue: example["name"]?.asText ?? ""))
        }
        for example in try cases("empty", of: "first-time") {
            let isEmpty = try profile(example["profile"]).hasNoContent
            #expect(isEmpty == example["expected"]?.asFlag, Comment(rawValue: example["name"]?.asText ?? ""))
        }
    }

    @Test func aNewProfileLosesNothing() throws {
        for example in try cases("keepEverything", of: "first-time") {
            let kept = try profile(example["device"]).keepingEverything(against: profile(example["file"]))
            #expect(try kept == profile(example["expected"]), Comment(rawValue: example["name"]?.asText ?? ""))
        }
    }

    @Test func brokenForeignAndNewerFilesAreRefused() throws {
        let examples = try #require(try JSONValue(data: Fixture.data("file")).asObject)
        for (key, error) in [("broken", SyncFile.ReadError.broken), ("newer", .newer)] {
            let texts = list(examples[key]).compactMap(\.asText)
            #expect(!texts.isEmpty)
            for text in texts {
                #expect(throws: error, Comment(rawValue: text)) { try SyncFile(data: Data(text.utf8)) }
            }
        }
    }

    @Test func whatOnlyANewerAppUnderstandsStays() throws {
        for example in try cases("merged", of: "file") {
            let name = Comment(rawValue: example["name"]?.asText ?? "")
            let old = try SyncFile(data: JSONEncoder().encode(example["file"]))
            let merged = old.merged(with: try file(example["device"]).keepingUnknownFields(of: old))

            #expect(try JSONValue(data: merged.data()) == example["expected"], name)
            #expect(try SyncFile(data: merged.data()) == merged, name)
            // Otherwise every device would write the file again and again, because it never looks finished
            #expect(try merged.merged(with: file(example["device"]).keepingUnknownFields(of: merged)) == merged, name)
        }
        for example in try cases("changedFields", of: "file") {
            let (old, understood, device) = (example["old"]?.asObject, example["understood"]?.asObject, example["device"]?.asObject)
            let changed = SyncValues.changeFields(of: old ?? [:], understood: understood ?? [:], new: device ?? [:])
            #expect(changed == example["expected"]?.asObject, Comment(rawValue: example["name"]?.asText ?? ""))
        }
    }

    @Test func numbersStayAsTheyAre() throws {
        let text = #"{"big":9007199254740993,"broken":590.5,"flag":true,"one":1,"slash":"a/b"}"#
        let json = try JSONValue(data: Data(text.utf8))
        #expect(json.asObject?["big"] == .whole(9_007_199_254_740_993))
        #expect(json.asObject?["flag"] == .flag(true))
        #expect(json.asObject?["one"] == .whole(1))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        #expect(String(decoding: try encoder.encode(json), as: UTF8.self) == text)
    }
}
