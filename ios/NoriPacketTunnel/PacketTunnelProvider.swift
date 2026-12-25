import Foundation
import MXray
import NetworkExtension

final class PacketTunnelProvider: NEPacketTunnelProvider {
    private let worker = DispatchQueue(label: "org.nori.tunnel")
    private var core: XrayBridge?
    private var generation = 0

    override func startTunnel(options: [String: NSObject]?,
                              completionHandler: @escaping (Error?) -> Void) {
        guard let json = options?["configJson"] as? String,
              let dns = options?["dnsServer"] as? String, !dns.isEmpty,
              let resources = Bundle.main.resourceURL,
              Bundle.main.url(forResource: "geoip", withExtension: "dat") != nil,
              Bundle.main.url(forResource: "geosite", withExtension: "dat") != nil else {
            completionHandler(TunnelError.missingConfiguration)
            return
        }

        worker.async {
            self.generation += 1
            let current = self.generation
            let settings = XrayTunnelSettings(dnsServers: [dns], mtu: 1400)
            let network = settings.makeNetworkSettings()
            let v6 = NEIPv6Settings(addresses: ["fd7a:115c:a1e0::2"], networkPrefixLengths: [64])
            v6.includedRoutes = [NEIPv6Route.default()]
            network.ipv6Settings = v6

            self.setTunnelNetworkSettings(network) { error in
                self.worker.async {
                    guard current == self.generation else {
                        completionHandler(TunnelError.cancelled)
                        return
                    }
                    if let error = error {
                        completionHandler(error)
                        return
                    }
                    let engine = XrayBridge(packetFlow: self.packetFlow)
                    engine.tunMTU = settings.mtu
                    engine.onPacketPathFailure = { [weak self] _ in
                        self?.worker.async { [weak self] in
                            guard let self = self, current == self.generation else { return }
                            self.cancelTunnelWithError(TunnelError.packetFlow)
                        }
                    }
                    // MXray loads this file synchronously. Keep it out of the profile and backups.
                    let file = FileManager.default.temporaryDirectory.appendingPathComponent("nori.json")
                    defer { try? FileManager.default.removeItem(at: file) }
                    do {
                        try engine.start(config: .json(json), dataDir: resources,
                                         finalConfigPath: file, sniffing: .default)
                        self.core = engine
                        completionHandler(nil)
                    } catch {
                        engine.stop()
                        completionHandler(TunnelError.coreStart)
                    }
                }
            }
        }
    }

    override func stopTunnel(with reason: NEProviderStopReason,
                             completionHandler: @escaping () -> Void) {
        worker.async {
            self.generation += 1
            self.core?.stop()
            self.core = nil
            completionHandler()
        }
    }

    private enum TunnelError: Error {
        case missingConfiguration, cancelled, packetFlow, coreStart
    }
}
