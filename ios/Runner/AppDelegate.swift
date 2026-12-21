import Flutter
import Network
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
    private var eventSink: FlutterEventSink?
    private var browser: NWBrowser?
    private var listener: NWListener?
    private var peersById: [String: [String: Any]] = [:]
    private var localDeviceId: String = ""
    private var localDeviceName: String = "KYY-iOS"

    override func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        GeneratedPluginRegistrant.register(with: self)

        if let controller = window?.rootViewController as? FlutterViewController {
            let methodChannel = FlutterMethodChannel(
                name: "kyy_sosial/lan_nsd",
                binaryMessenger: controller.binaryMessenger
            )
            methodChannel.setMethodCallHandler { [weak self] call, result in
                guard let self = self else { return }
                switch call.method {
                case "startDiscoveryAndAdvertise":
                    let args = call.arguments as? [String: Any]
                    let rawType = (args?["serviceType"] as? String) ?? "_kyysosial._tcp."
                    let serviceType = rawType.trimmingCharacters(in: CharacterSet(charactersIn: "."))
                    let port = (args?["port"] as? Int) ?? 45454
                    self.localDeviceId = (args?["deviceId"] as? String) ?? ""
                    self.localDeviceName = (args?["deviceName"] as? String) ?? "KYY-iOS"
                    self.startAdvertise(serviceType: serviceType, port: port)
                    self.startBrowser(serviceType: serviceType)
                    result(nil)
                case "stopDiscoveryAndAdvertise":
                    self.stopAll()
                    result(nil)
                default:
                    result(FlutterMethodNotImplemented)
                }
            }

            let eventChannel = FlutterEventChannel(
                name: "kyy_sosial/lan_nsd_events",
                binaryMessenger: controller.binaryMessenger
            )
            eventChannel.setStreamHandler(self)
        }

        return super.application(application, didFinishLaunchingWithOptions: launchOptions)
    }

    private func startAdvertise(serviceType: String, port: Int) {
        listener?.cancel()
        guard let nwPort = NWEndpoint.Port(rawValue: UInt16(port)) else { return }
        let params = NWParameters.tcp
        params.includePeerToPeer = true

        guard let nwListener = try? NWListener(using: params, on: nwPort) else { return }
        let suffix = String(localDeviceId.prefix(6))
        let advertisedName = suffix.isEmpty ? localDeviceName : "\(localDeviceName)-\(suffix)"
        nwListener.service = NWListener.Service(name: advertisedName, type: serviceType)
        nwListener.newConnectionHandler = { conn in
            conn.cancel()
        }
        nwListener.start(queue: .global(qos: .utility))
        listener = nwListener
    }

    private func startBrowser(serviceType: String) {
        browser?.cancel()
        let descriptor = NWBrowser.Descriptor.bonjour(type: serviceType, domain: "local.")
        let params = NWParameters.tcp
        params.includePeerToPeer = true

        let nwBrowser = NWBrowser(for: descriptor, using: params)
        nwBrowser.browseResultsChangedHandler = { [weak self] results, _ in
            guard let self = self else { return }
            let suffix = String(self.localDeviceId.prefix(6))
            let selfServiceName = suffix.isEmpty ? self.localDeviceName : "\(self.localDeviceName)-\(suffix)"
            for result in results {
                guard case let .service(name, _, _, _) = result.endpoint else { continue }
                if name == self.localDeviceName || name == selfServiceName { continue }
                let id = "bonjour-\(name)"
                self.resolveEndpoint(id: id, name: name, endpoint: result.endpoint)
            }
        }
        nwBrowser.start(queue: .main)
        browser = nwBrowser
    }

    private func resolveEndpoint(id: String, name: String, endpoint: NWEndpoint) {
        let conn = NWConnection(to: endpoint, using: .tcp)
        conn.stateUpdateHandler = { [weak self] state in
            guard let self = self else { return }
            if case .ready = state {
                if let remote = conn.currentPath?.remoteEndpoint,
                   case let .hostPort(host, port) = remote {
                    let cleanHost = "\(host)".components(separatedBy: "%").first ?? "\(host)"
                    if !cleanHost.isEmpty {
                        self.peersById[id] = [
                            "id": id,
                            "name": name,
                            "hostIp": cleanHost,
                            "port": Int(port.rawValue),
                            "signalDbm": -54
                        ]
                        DispatchQueue.main.async {
                            self.eventSink?(Array(self.peersById.values))
                        }
                    }
                }
                conn.cancel()
            } else if case .failed = state {
                conn.cancel()
            }
        }
        conn.start(queue: .global(qos: .utility))
    }

    private func stopAll() {
        browser?.cancel()
        browser = nil
        listener?.cancel()
        listener = nil
        peersById.removeAll()
        DispatchQueue.main.async {
            self.eventSink?([])
        }
    }
}

extension AppDelegate: FlutterStreamHandler {
    func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
        eventSink = events
        events(Array(peersById.values))
        return nil
    }

    func onCancel(withArguments arguments: Any?) -> FlutterError? {
        eventSink = nil
        return nil
    }
}
