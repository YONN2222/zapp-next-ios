import Foundation
import Network
import Combine

final class NetworkMonitor: ObservableObject {
    static let shared = NetworkMonitor()

    enum ConnectionType {
        case wifi
        case cellular
        case wired
        case none
    }

    @Published private(set) var connectionType: ConnectionType = .none
    private var isLowDataMode = false
    /// Changes between Wi-Fi, mobile network and VPN, for example "en,utun". Empty until the system has told it.
    private(set) var network = ""

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "NetworkMonitorQueue")

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            self?.updateConnectionType(with: path)
        }
        monitor.start(queue: queue)
    }

    var isOnWiFi: Bool {
        switch connectionType {
        case .wifi, .wired:
            return true
        case .cellular, .none:
            return false
        }
    }

    /// Then only what the user really asks for is loaded.
    var savesData: Bool {
        isLowDataMode || connectionType == .cellular
    }

    var hasConnection: Bool {
        connectionType != .none
    }

    func retryConnectionCheck() {
        queue.async { [weak self] in
            guard let self else { return }
            let path = self.monitor.currentPath
            self.updateConnectionType(with: path)
        }
    }

    private func updateConnectionType(with path: NWPath) {
        let type = connectionType(from: path)
        let isLowDataMode = path.isConstrained
        let network = path.availableInterfaces.map { String($0.name.prefix { !$0.isNumber }) }.joined(separator: ",")
        DispatchQueue.main.async {
            self.isLowDataMode = isLowDataMode
            self.network = network
            self.connectionType = type
        }
    }

    private func connectionType(from path: NWPath) -> ConnectionType {
        guard path.status == .satisfied else { return .none }

        if path.usesInterfaceType(.wifi) {
            return .wifi
        }
        if path.usesInterfaceType(.cellular) {
            return .cellular
        }
        if path.usesInterfaceType(.wiredEthernet) {
            return .wired
        }
        return .none
    }
}
