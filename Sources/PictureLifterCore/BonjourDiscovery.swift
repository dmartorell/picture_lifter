#if canImport(Network)
import Foundation
import Network

/// Advertises a configured Mac receptor on the local Wi-Fi only. The TXT identity is checked against
/// the locally persisted trusted identity before the iPhone makes it selectable.
public final class BonjourMacAdvertiser: @unchecked Sendable {
    public static let serviceType = "_picturelifter._tcp"
    private var listener: NWListener?
    private var invitation: PairingInvitation?
    private var onPairingConfirmed: (@Sendable () -> Void)?

    public init() {}

    public func start(macID: String, macName: String, publicIdentity: String) throws {
        guard listener == nil else { return }
        let listener = try NWListener(using: .tcp, on: .any)
        listener.service = NWListener.Service(
            name: macName,
            type: Self.serviceType,
            domain: nil,
            txtRecord: NWTXTRecord(["id": macID, "identity": publicIdentity])
        )
        listener.newConnectionHandler = { [weak self] connection in self?.respond(to: connection) }
        listener.start(queue: .main)
        self.listener = listener
    }

    public func beginPairing(invitation: PairingInvitation, onConfirmed: @escaping @Sendable () -> Void) {
        self.invitation = invitation
        onPairingConfirmed = onConfirmed
    }

    public func endPairing() {
        invitation = nil
        onPairingConfirmed = nil
    }

    public func stop() {
        listener?.cancel()
        listener = nil
        endPairing()
    }

    private func respond(to connection: NWConnection) {
        connection.start(queue: .main)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64) { [weak self] data, _, _, _ in
            guard let self, let invitation = self.invitation, let data,
                  let submittedCode = String(data: data, encoding: .utf8),
                  let code = ShortPairingCode(submittedCode), code == invitation.shortCode,
                  let payload = try? invitation.qrPayload(),
                  let envelope = try? SecureTransferEnvelope.seal(
                    Data(payload.utf8),
                    resourceID: "pairing-invitation",
                    receiverID: invitation.macID,
                    secret: code.pairingKey
                  ),
                  let response = try? JSONEncoder().encode(envelope) else {
                connection.cancel()
                return
            }
            connection.send(content: response, completion: .contentProcessed { [weak self] error in
                connection.cancel()
                guard error == nil else { return }
                let confirmed = self?.onPairingConfirmed
                self?.endPairing()
                confirmed?()
            })
        }
    }
}

/// Browses the local Wi-Fi domain; callers still pass every result through `PairingBook.discovered`.
/// `NetServiceBrowser` avoids the defunct XPC connection observed when restarting `NWBrowser` on iOS.
public final class BonjourMacBrowser: NSObject, @unchecked Sendable, NetServiceBrowserDelegate, NetServiceDelegate {
    private var browser: NetServiceBrowser?
    private var services: [ObjectIdentifier: NetService] = [:]
    private var discovered: [String: BonjourMacEndpoint] = [:]
    private var endpoints: [String: NWEndpoint] = [:]
    public var onUpdate: (@Sendable ([BonjourMacEndpoint]) -> Void)?

    public override init() { super.init() }

    public func start() {
        guard browser == nil else { return }
        let browser = NetServiceBrowser()
        browser.delegate = self
        browser.searchForServices(ofType: "\(BonjourMacAdvertiser.serviceType).", inDomain: "local.")
        self.browser = browser
    }

    public func stop() {
        services.values.forEach { $0.stop() }
        browser?.stop()
        browser = nil
        services = [:]
        discovered = [:]
        endpoints = [:]
    }

    public func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService, moreComing: Bool) {
        services[ObjectIdentifier(service)] = service
        service.delegate = self
        service.resolve(withTimeout: 5)
    }

    public func netServiceBrowser(_ browser: NetServiceBrowser, didRemove service: NetService, moreComing: Bool) {
        services.removeValue(forKey: ObjectIdentifier(service))
        rebuildDiscovery()
    }

    public func netServiceBrowser(_ browser: NetServiceBrowser, didNotSearch errorDict: [String: NSNumber]) {
        guard self.browser === browser else { return }
        discovered = [:]
        endpoints = [:]
        onUpdate?([])
        browser.stop()
        self.browser = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.start() }
    }

    public func netServiceDidResolveAddress(_ sender: NetService) { publish(sender) }
    public func netService(_ sender: NetService, didUpdateTXTRecord data: Data) { publish(sender) }

    private func publish(_ service: NetService) {
        guard let data = service.txtRecordData() else { return }
        let record = NetService.dictionary(fromTXTRecord: data)
        guard let idData = record["id"], let identityData = record["identity"],
              let id = String(data: idData, encoding: .utf8),
              let identity = String(data: identityData, encoding: .utf8) else { return }
        discovered[id] = BonjourMacEndpoint(macID: id, publicIdentity: identity, host: service.hostName, port: service.port)
        endpoints[id] = .service(name: service.name, type: BonjourMacAdvertiser.serviceType, domain: "local.", interface: nil)
        onUpdate?(Array(discovered.values))
    }

    private func rebuildDiscovery() {
        discovered = [:]
        endpoints = [:]
        services.values.forEach { publish($0) }
        onUpdate?(Array(discovered.values))
    }

    /// Confirms that a scanned Mac is currently reachable, instead of waiting for another Bonjour update.
    public func isAvailable(_ invitation: PairingInvitation) async -> Bool {
        let endpoint = endpoints[invitation.macID] ?? .service(
            name: invitation.macName,
            type: BonjourMacAdvertiser.serviceType,
            domain: "local.",
            interface: nil
        )
        return await requestInvitation(from: endpoint, using: invitation.shortCode) == invitation
    }

    /// Requests a QR-equivalent invitation from a nearby Mac only after its displayed short code matches.
    public func invitation(for shortCode: ShortPairingCode) async -> PairingInvitation? {
        for endpoint in endpoints.values {
            if let invitation = await requestInvitation(from: endpoint, using: shortCode) {
                return invitation
            }
        }
        return nil
    }

    private func requestInvitation(from endpoint: NWEndpoint, using shortCode: ShortPairingCode) async -> PairingInvitation? {
        let connection = NWConnection(to: endpoint, using: .tcp)
        let request = InvitationRequest(connection: connection)
        return await withCheckedContinuation { continuation in
            request.install(continuation)
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { request.finish(nil) }
            connection.stateUpdateHandler = { state in
                switch state {
                case .failed, .waiting, .cancelled:
                    request.finish(nil)
                default:
                    break
                }
            }
            connection.start(queue: .main)
            connection.send(content: Data(shortCode.value.utf8), completion: .contentProcessed { error in
                guard error == nil else { request.finish(nil); return }
                connection.receive(minimumIncompleteLength: 1, maximumLength: 8_192) { data, _, _, _ in
                    guard let data,
                          let envelope = try? JSONDecoder().decode(SecureTransferEnvelope.self, from: data),
                          let payloadData = try? envelope.open(secret: shortCode.pairingKey),
                          let payload = String(data: payloadData, encoding: .utf8) else {
                        request.finish(nil)
                        return
                    }
                    request.finish(try? PairingInvitation(qrPayload: payload))
                }
            })
        }
    }

    private final class InvitationRequest: @unchecked Sendable {
        private let connection: NWConnection
        private let lock = NSLock()
        private var continuation: CheckedContinuation<PairingInvitation?, Never>?

        init(connection: NWConnection) { self.connection = connection }

        func install(_ continuation: CheckedContinuation<PairingInvitation?, Never>) {
            lock.lock()
            self.continuation = continuation
            lock.unlock()
        }

        func finish(_ invitation: PairingInvitation?) {
            lock.lock()
            let continuation = self.continuation
            self.continuation = nil
            lock.unlock()
            guard let continuation else { return }
            connection.cancel()
            continuation.resume(returning: invitation)
        }
    }
}
#endif
