import AVFoundation
import Foundation
import UIKit

/// Why a download has failed for good.
nonisolated enum DownloadError: String, Codable, Error {
    case blocked, gone, storage, connection, other

    init(_ error: any Error) {
        switch error {
        case let error as DownloadError:
            self = error
        case let error as HTTPClient.StatusError:
            self = .of(statusCode: error.statusCode)
        case is VideoBlockedError:
            self = .blocked
        case let error as URLError:
            self = .of(error.code)
        default:
            let reason = (error as NSError).userInfo[NSUnderlyingErrorKey] as? URLError
            self = Self.isFullDisk(error) ? .storage : reason.map { .of($0.code) } ?? .other
        }
    }

    static func isFullDisk(_ error: any Error) -> Bool {
        let error = error as NSError
        let codes = [
            (NSPOSIXErrorDomain, Int(ENOSPC)),
            (NSCocoaErrorDomain, CocoaError.Code.fileWriteOutOfSpace.rawValue),
            (AVFoundationErrorDomain, AVError.Code.diskFull.rawValue)
        ]
        return codes.contains { $0 == (error.domain, error.code) }
    }

    private static func of(statusCode: Int) -> DownloadError {
        switch statusCode {
        case 401, 403, 451: .blocked
        case 404, 410: .gone
        // The loaded part does not fit to the file any more
        case 416: .other
        default: .connection
        }
    }

    private static func of(_ code: URLError.Code) -> DownloadError {
        switch code {
        case .cannotCreateFile, .cannotOpenFile, .cannotCloseFile, .cannotWriteToFile, .cannotRemoveFile, .cannotMoveFile:
            .storage
        case .noPermissionsToReadFile:
            .blocked
        case .unknown, .badURL, .unsupportedURL:
            .other
        default:
            .connection
        }
    }
}

/// The only place that decides whether a download may run now and when it is tried again. Tests replace the values.
@MainActor
struct DownloadConditions {
    static let live = DownloadConditions(
        connection: { NetworkMonitor.shared.connectionType },
        wifiOnly: { AppSettings.shared.downloadOverWifiOnly },
        freeBytes: { DownloadConditions.freeBytesOnDevice() },
        isAppActive: { UIApplication.shared.applicationState == .active },
        retryDelays: [.seconds(5), .seconds(15), .seconds(30)]
    )

    /// The system needs some space for itself.
    static let reservedBytes: Int64 = 200_000_000

    var connection: () -> NetworkMonitor.ConnectionType
    var wifiOnly: () -> Bool
    /// Nil if the system does not say it.
    var freeBytes: () -> Int64?
    var isAppActive: () -> Bool
    /// One for every new try after a lost connection.
    var retryDelays: [Duration]

    /// Nil if the network can be used.
    var networkWait: DownloadStatus? {
        switch connection() {
        case .wifi, .wired: nil
        case .cellular: wifiOnly() ? .waitingForWifi : nil
        case .none: wifiOnly() ? .waitingForWifi : .waitingForInternet
        }
    }

    func lacksSpace(for bytes: Int64) -> Bool {
        guard let free = freeBytes() else { return false }
        return free < bytes + Self.reservedBytes
    }

    /// Nil after the last try. A busy server can ask for more time, but at most 15 minutes.
    func delay(beforeRetry number: Int, after error: any Error) -> Duration? {
        guard retryDelays.indices.contains(number) else { return nil }
        let wanted = (error as? HTTPClient.StatusError)?.retryAfter ?? 0
        return max(retryDelays[number], .seconds(min(wanted, 900)))
    }

    private static func freeBytesOnDevice() -> Int64? {
        let keys: Set<URLResourceKey> = [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey]
        guard let values = try? URL.documentsDirectory.resourceValues(forKeys: keys) else { return nil }
        // The first one also counts what the system can clear, but is 0 inside of app extensions
        if let bytes = values.volumeAvailableCapacityForImportantUsage, bytes > 0 { return bytes }
        return values.volumeAvailableCapacity.map(Int64.init)
    }
}
