import Foundation
#if canImport(CryptoKit)
import CryptoKit
#endif
#if canImport(Security)
import Security
#endif

public struct PairedMac: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public var name: String
    /// Stable receiver identity advertised in Bonjour TXT metadata. It is never replaced silently.
    public let publicIdentity: String
    public var isReachable: Bool

    public init(id: String, name: String, publicIdentity: String, isReachable: Bool = false) {
        self.id = id
        self.name = name
        self.publicIdentity = publicIdentity
        self.isReachable = isReachable
    }
}

public struct PairingInvitation: Codable, Equatable, Sendable {
    public static let scheme = "picturelifter-pairing-v1"

    public let macID: String
    public let macName: String
    public let publicIdentity: String
    /// A random 256-bit secret delivered by QR, or by the authenticated short-code exchange.
    public let sharedSecret: Data

    public init(macID: String, macName: String, publicIdentity: String, sharedSecret: Data) {
        self.macID = macID
        self.macName = macName
        self.publicIdentity = publicIdentity
        self.sharedSecret = sharedSecret
    }

    public func qrPayload() throws -> String {
        let data = try JSONEncoder().encode(self)
        return "\(Self.scheme):\(data.base64EncodedString())"
    }

    public init(qrPayload: String) throws {
        guard let encoded = qrPayload.split(separator: ":", maxSplits: 1).last,
              qrPayload.hasPrefix("\(Self.scheme):"),
              let data = Data(base64Encoded: String(encoded)) else {
            throw PairingError.invalidInvitation
        }
        self = try JSONDecoder().decode(Self.self, from: data)
    }

    public var shortCode: ShortPairingCode { ShortPairingCode(secret: sharedSecret) }
}

public struct ShortPairingCode: Codable, Equatable, Hashable, Sendable, CustomStringConvertible {
    public let value: String

    public init(secret: Data) {
        let digest = SHA256ResourceHasher().hash(secret)
        value = String(digest.prefix(6)).uppercased()
    }

    public init?(_ value: String) {
        let normalized = value.uppercased().filter { $0.isLetter || $0.isNumber }
        guard normalized.count == 6 else { return nil }
        self.value = normalized
    }

    public var description: String { "\(value.prefix(3))-\(value.suffix(3))" }

    public var pairingKey: Data {
        #if canImport(CryptoKit)
        return Data(SHA256.hash(data: Data(value.utf8)))
        #else
        return Data(value.utf8)
        #endif
    }
}

public enum PairingError: Error, Equatable, Sendable {
    case invalidInvitation
    case identityMismatch
    case duplicateIdentity
    case shortCodeNotFound
    case invalidSharedSecret
    case encryptionUnavailable
    case authenticationFailed
}

public protocol PairingStore: Sendable {
    func load() async -> [PairedMac]
    func save(_ pairings: [PairedMac]) async
}

public actor InMemoryPairingStore: PairingStore {
    private var pairings: [PairedMac]
    public init(pairings: [PairedMac] = []) { self.pairings = pairings }
    public func load() async -> [PairedMac] { pairings }
    public func save(_ pairings: [PairedMac]) async { self.pairings = pairings }
}

/// JSON persistence is intended for the non-secret trusted receiver identity only.
public actor JSONFilePairingStore: PairingStore {
    private let fileURL: URL
    public init(fileURL: URL) { self.fileURL = fileURL }
    public func load() async -> [PairedMac] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        return (try? JSONDecoder().decode([PairedMac].self, from: data)) ?? []
    }
    public func save(_ pairings: [PairedMac]) async {
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let data = try? JSONEncoder().encode(pairings) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}

public protocol PairingSecretStore: Sendable {
    func secret(for macID: String) async -> Data?
    func save(_ secret: Data, for macID: String) async
    func removeSecret(for macID: String) async
}

public actor InMemoryPairingSecretStore: PairingSecretStore {
    private var secrets: [String: Data] = [:]
    public init() {}
    public func secret(for macID: String) async -> Data? { secrets[macID] }
    public func save(_ secret: Data, for macID: String) async { secrets[macID] = secret }
    public func removeSecret(for macID: String) async { secrets.removeValue(forKey: macID) }
}

#if canImport(Security)
/// Persists pairing key material in the platform keychain, never in the JSON identity record.
public actor KeychainPairingSecretStore: PairingSecretStore {
    private let service: String
    public init(service: String = "com.picturelifter.pairings") { self.service = service }
    public func secret(for macID: String) async -> Data? {
        let query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: macID, kSecReturnData: true]
        var value: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &value) == errSecSuccess else { return nil }
        return value as? Data
    }
    public func save(_ secret: Data, for macID: String) async {
        let query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: macID]
        let attributes: [CFString: Any] = [kSecValueData: secret, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlock]
        if SecItemUpdate(query as CFDictionary, attributes as CFDictionary) == errSecItemNotFound {
            var item = query
            attributes.forEach { item[$0.key] = $0.value }
            SecItemAdd(item as CFDictionary, nil)
        }
    }
    public func removeSecret(for macID: String) async {
        SecItemDelete([kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: macID] as CFDictionary)
    }
}
#endif

/// Trusted receiver identities are durable while key material remains in the supplied secure store.
public actor PairingBook {
    private let store: any PairingStore
    private let secrets: any PairingSecretStore
    private var pairings: [String: PairedMac]

    public init(store: any PairingStore = InMemoryPairingStore(), secrets: any PairingSecretStore = InMemoryPairingSecretStore()) {
        self.store = store
        self.secrets = secrets
        self.pairings = [:]
    }

    private func ensureLoaded() async {
        guard pairings.isEmpty else { return }
        pairings = Dictionary(uniqueKeysWithValues: (await store.load()).map { ($0.id, $0) })
    }

    public func pair(_ invitation: PairingInvitation) async throws -> PairedMac {
        guard invitation.sharedSecret.count == 32 else { throw PairingError.invalidSharedSecret }
        await ensureLoaded()
        if let existing = pairings[invitation.macID] {
            guard existing.publicIdentity == invitation.publicIdentity else { throw PairingError.identityMismatch }
            return existing
        }
        guard !pairings.values.contains(where: { $0.publicIdentity == invitation.publicIdentity }) else { throw PairingError.duplicateIdentity }
        let mac = PairedMac(id: invitation.macID, name: invitation.macName, publicIdentity: invitation.publicIdentity)
        pairings[mac.id] = mac
        await secrets.save(invitation.sharedSecret, for: mac.id)
        await store.save(Array(pairings.values))
        return mac
    }

    /// The short code is only accepted when it resolves to an invitation obtained from the local receiver.
    public func pair(shortCode: ShortPairingCode, invitations: [PairingInvitation]) async throws -> PairedMac {
        guard let invitation = invitations.first(where: { $0.shortCode == shortCode }) else { throw PairingError.shortCodeNotFound }
        return try await pair(invitation)
    }

    public func rename(id: String, to name: String) async {
        await ensureLoaded()
        guard var mac = pairings[id] else { return }
        mac.name = name
        pairings[id] = mac
        await store.save(Array(pairings.values))
    }

    public func revoke(id: String) async {
        await ensureLoaded()
        pairings.removeValue(forKey: id)
        await secrets.removeSecret(for: id)
        await store.save(Array(pairings.values))
    }

    /// Bonjour presence changes reachability only after the advertised stable identity matches.
    public func discovered(_ endpoint: BonjourMacEndpoint) async -> PairedMac? {
        await ensureLoaded()
        guard var mac = pairings[endpoint.macID], mac.publicIdentity == endpoint.publicIdentity else { return nil }
        mac.isReachable = endpoint.isReachable
        pairings[mac.id] = mac
        await store.save(Array(pairings.values))
        return mac
    }

    public func discovered(id: String, identity: String, reachable: Bool) async -> PairedMac? {
        await discovered(BonjourMacEndpoint(macID: id, publicIdentity: identity, host: nil, port: nil, isReachable: reachable))
    }

    /// Applies a complete Bonjour snapshot, marking paired Macs absent from it as unavailable.
    public func updateDiscovery(_ endpoints: [BonjourMacEndpoint]) async {
        await ensureLoaded()
        for (id, var mac) in pairings {
            mac.isReachable = endpoints.contains { $0.macID == id && $0.publicIdentity == mac.publicIdentity && $0.isReachable }
            pairings[id] = mac
        }
        await store.save(Array(pairings.values))
    }

    public func trustedSecret(for macID: String) async -> Data? {
        await ensureLoaded()
        guard pairings[macID] != nil else { return nil }
        return await secrets.secret(for: macID)
    }

    public func all() async -> [PairedMac] {
        await ensureLoaded()
        return pairings.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

public struct BonjourMacEndpoint: Equatable, Sendable {
    public let macID: String
    public let publicIdentity: String
    public let host: String?
    public let port: Int?
    public let isReachable: Bool

    public init(macID: String, publicIdentity: String, host: String?, port: Int?, isReachable: Bool = true) {
        self.macID = macID; self.publicIdentity = publicIdentity; self.host = host; self.port = port; self.isReachable = isReachable
    }
}

public struct SecureTransferEnvelope: Codable, Equatable, Sendable {
    public let receiverID: String
    public let resourceID: String
    public let encryptedPayload: Data

    public static func seal(_ payload: Data, resourceID: String, receiverID: String, secret: Data) throws -> Self {
        #if canImport(CryptoKit)
        guard secret.count == 32 else { throw PairingError.invalidSharedSecret }
        let authenticatedData = Data("\(receiverID)|\(resourceID)".utf8)
        let box = try ChaChaPoly.seal(payload, using: SymmetricKey(data: secret), authenticating: authenticatedData)
        return Self(receiverID: receiverID, resourceID: resourceID, encryptedPayload: box.combined)
        #else
        throw PairingError.encryptionUnavailable
        #endif
    }

    public func open(secret: Data) throws -> Data {
        #if canImport(CryptoKit)
        guard secret.count == 32 else { throw PairingError.invalidSharedSecret }
        do {
            return try ChaChaPoly.open(ChaChaPoly.SealedBox(combined: encryptedPayload), using: SymmetricKey(data: secret), authenticating: Data("\(receiverID)|\(resourceID)".utf8))
        } catch { throw PairingError.authenticationFailed }
        #else
        throw PairingError.encryptionUnavailable
        #endif
    }
}
