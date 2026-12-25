import Flutter
import NetworkExtension
import UIKit

@MainActor
final class NoriVPN {
    private static weak var shared: NoriVPN?
    private static var pendingDeepLink: String?

    private let channel: FlutterMethodChannel
    private let providerID = Bundle.main.bundleIdentifier! + ".PacketTunnel"
    private var manager: NETunnelProviderManager?
    private var observer: NSObjectProtocol?
    private var operation: Task<Void, Never>?
    private var generation = 0
    private var preparing = false
    private var requested = false
    private var deepLinkReady = false
    private var nodeID: String {
        get { UserDefaults.standard.string(forKey: "nori.vpn.node") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "nori.vpn.node") }
    }

    init(messenger: FlutterBinaryMessenger) {
        channel = FlutterMethodChannel(name: "org.flozvpn/native_status", binaryMessenger: messenger)
        Self.shared = self
        channel.setMethodCallHandler { [weak self] call, result in
            Task { @MainActor in
                self?.handle(call, result)
            }
        }
        observer = NotificationCenter.default.addObserver(
            forName: .NEVPNStatusDidChange, object: nil, queue: .main
        ) { [weak self] notification in
            Task { @MainActor in
                guard let self = self, let connection = notification.object as? NEVPNConnection,
                      connection === self.manager?.connection, !self.preparing else { return }
                self.publish()
            }
        }
    }

    deinit {
        if let observer = observer { NotificationCenter.default.removeObserver(observer) }
    }

    nonisolated static func handleIncomingURL(_ url: URL) {
        guard url.scheme?.lowercased() == "nori" else { return }
        let raw = url.absoluteString
        Task { @MainActor in
            if let vpn = shared, vpn.deepLinkReady {
                vpn.channel.invokeMethod("onDeepLink", arguments: raw)
            } else {
                pendingDeepLink = raw
            }
        }
    }

    private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
        switch call.method {
        case "getInitialDeepLink":
            deepLinkReady = true
            let link = Self.pendingDeepLink
            Self.pendingDeepLink = nil
            result(link)
        case "getVpnState", "isVpnRunning":
            Task {
                do {
                    if manager == nil && !preparing { try await load() }
                    let state = snapshot()
                    if call.method == "getVpnState" { result(state) }
                    else { result(state["running"]) }
                } catch {
                    result(FlutterError(code: "vpn_profile", message: "Не удалось прочитать профиль VPN", details: nil))
                }
            }
        case "startVpn", "stopVpn":
            generation += 1
            let ticket = generation
            let previous = operation
            let start = call.method == "startVpn"
            preparing = start
            requested = false
            operation = Task {
                await previous?.value
                guard ticket == generation else { result("cancelled"); return }
                do {
                    if manager == nil { try await load() }
                    guard ticket == generation else { result("cancelled"); return }
                    if !start {
                        manager?.connection.stopVPNTunnel()
                        result("stopped")
                        return
                    }
                    guard let args = call.arguments as? [String: Any],
                          let config = args["configJson"] as? String,
                          let dns = args["dnsServer"] as? String else { throw Failure.config }
                    let vpn = manager ?? NETunnelProviderManager()
                    manager = vpn
                    if vpn.connection.status != .disconnected && vpn.connection.status != .invalid {
                        vpn.connection.stopVPNTunnel()
                        for _ in 0..<100 {
                            if vpn.connection.status == .disconnected || ticket != generation { break }
                            try await Task.sleep(nanoseconds: 100_000_000)
                        }
                        guard ticket == generation else { result("cancelled"); return }
                        guard vpn.connection.status == .disconnected else { throw Failure.timeout }
                    }
                    if !vpn.isEnabled || vpn.protocolConfiguration == nil || vpn.connection.status == .invalid {
                        let proto = NETunnelProviderProtocol()
                        proto.providerBundleIdentifier = providerID
                        proto.serverAddress = "Nori"
                        vpn.protocolConfiguration = proto
                        vpn.localizedDescription = "Nori"
                        vpn.isEnabled = true
                        try await vpn.saveToPreferences()
                        try await vpn.loadFromPreferences()
                    }
                    guard ticket == generation else { result("cancelled"); return }
                    guard let session = vpn.connection as? NETunnelProviderSession else { throw Failure.config }
                    nodeID = args["nodeId"] as? String ?? ""
                    try session.startTunnel(options: ["configJson": config as NSString, "dnsServer": dns as NSString])
                    preparing = false
                    requested = true
                    result("started")
                    if session.status == .connected { publish() }
                    Task { [weak self] in
                        try? await Task.sleep(nanoseconds: 30_000_000_000)
                        guard let self = self, ticket == self.generation, self.requested else { return }
                        if session.status != .connected { session.stopVPNTunnel() }
                        self.publish(timeout: session.status != .connected)
                    }
                } catch {
                    guard ticket == generation else { result("cancelled"); return }
                    preparing = false
                    manager = nil // A denied or deleted profile must be reloaded on retry.
                    result("error:Не удалось запустить VPN. Проверьте разрешение iOS и профиль Nori.")
                }
            }
        case "getSubscriptionDeviceInfo":
            let dev = UIDevice.current
            let machine = Self.hardwareModel()
            result([
                "deviceOs": "iOS",
                "osVersion": dev.systemVersion,
                "deviceModel": machine.isEmpty ? dev.model : machine,
                "androidId": dev.identifierForVendor?.uuidString ?? ""
            ])
        case "getDeviceInfo":
            let dev = UIDevice.current
            result([
                "platform": "iOS",
                "manufacturer": "Apple",
                "model": Self.hardwareModel(),
                "osVersion": "iOS \(dev.systemVersion)",
                "vpnRunning": String(manager?.connection.status == .connected)
            ])
        default:
            result(FlutterMethodNotImplemented)
        }
    }

    private func load() async throws {
        let profiles = try await NETunnelProviderManager.loadAllFromPreferences()
        if manager == nil {
            manager = profiles.first {
                ($0.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == providerID
            }
        }
    }

    private func snapshot() -> [String: Any] {
        let connection = manager?.connection
        let status = connection?.status ?? .disconnected
        let connected = !preparing && status == .connected
        let pending = preparing || requested || status == .connecting || status == .reasserting
        return [
            "running": connected,
            "state": connected ? "connected" : (pending ? "connecting" : "disconnected"),
            "nodeId": nodeID,
            "startedAtMs": Int64((connection?.connectedDate?.timeIntervalSince1970 ?? 0) * 1000)
        ]
    }

    private func publish(timeout: Bool = false) {
        var state = snapshot()
        let status = manager?.connection.status
        if requested && (timeout || status == .disconnected || status == .invalid) {
            state["state"] = "error"
            state["running"] = false
            state["error"] = "iOS не удалось установить туннель. Проверьте конфигурацию Xray."
            requested = false
        } else if status == .connected {
            requested = false
        }
        channel.invokeMethod("onVpnStateChanged", arguments: state)
    }

    private static func hardwareModel() -> String {
        var sys = utsname()
        uname(&sys)
        return withUnsafePointer(to: &sys.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) {
                String(cString: $0)
            }
        }
    }

    private enum Failure: Error { case config, timeout }
}
