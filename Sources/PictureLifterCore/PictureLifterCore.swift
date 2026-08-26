import Foundation
#if canImport(CryptoKit)
import CryptoKit
#endif

public enum MediaType: String, Codable, Sendable { case image, video, livePhoto }

public struct MediaResource: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let originalName: String
    public let mediaType: MediaType
    public let byteCount: Int64
    public let captureDate: Date?
    public let isFavorite: Bool
    public let isRemoteICloudResource: Bool
    public let hash: String
    public let thumbnail: Data?

    public init(id: String, originalName: String, mediaType: MediaType, byteCount: Int64, captureDate: Date?, isFavorite: Bool = false, isRemoteICloudResource: Bool = false, hash: String, thumbnail: Data? = nil) {
        self.id = id; self.originalName = originalName; self.mediaType = mediaType; self.byteCount = byteCount
        self.captureDate = captureDate; self.isFavorite = isFavorite; self.isRemoteICloudResource = isRemoteICloudResource
        self.hash = hash; self.thumbnail = thumbnail
    }
}

public struct PairedMac: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public var name: String
    public let publicIdentity: String
    public var isReachable: Bool
    public init(id: String, name: String, publicIdentity: String, isReachable: Bool = false) {
        self.id = id; self.name = name; self.publicIdentity = publicIdentity; self.isReachable = isReachable
    }
}

public struct PairingPayload: Codable, Equatable, Sendable {
    public let macID: String
    public let macName: String
    public let publicIdentity: String
    public init(macID: String, macName: String, publicIdentity: String) { self.macID = macID; self.macName = macName; self.publicIdentity = publicIdentity }
}

public enum PairingError: Error, Equatable { case identityMismatch, duplicateIdentity }

/// Persist this store in the app container. A discovered Mac must match this identity before it is selectable.
public actor PairingBook {
    private var pairings: [String: PairedMac] = [:]
    public init() {}
    public func pair(_ payload: PairingPayload) throws -> PairedMac {
        if let old = pairings[payload.macID] {
            guard old.publicIdentity == payload.publicIdentity else { throw PairingError.identityMismatch }
            return old
        }
        guard !pairings.values.contains(where: { $0.publicIdentity == payload.publicIdentity }) else { throw PairingError.duplicateIdentity }
        let mac = PairedMac(id: payload.macID, name: payload.macName, publicIdentity: payload.publicIdentity)
        pairings[mac.id] = mac
        return mac
    }
    public func rename(id: String, to name: String) { pairings[id]?.name = name }
    public func revoke(id: String) { pairings.removeValue(forKey: id) }
    public func discovered(id: String, identity: String, reachable: Bool) -> PairedMac? {
        guard var mac = pairings[id], mac.publicIdentity == identity else { return nil }
        mac.isReachable = reachable; pairings[id] = mac; return mac
    }
    public func all() -> [PairedMac] { pairings.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending } }
}

public enum ResourceState: String, Codable, Sendable { case pending, sent, omitted, failed, unavailable }
public enum LotState: String, Codable, Sendable { case awaitingApproval, pending, transferring, verified, failed }

public struct LotResource: Identifiable, Codable, Equatable, Sendable {
    public let resource: MediaResource
    public var state: ResourceState
    public var macLocation: String?
    public var failureDescription: String?
    public var id: String { resource.id }
    public init(resource: MediaResource, state: ResourceState = .pending, macLocation: String? = nil, failureDescription: String? = nil) { self.resource = resource; self.state = state; self.macLocation = macLocation; self.failureDescription = failureDescription }
}

public struct TransferLot: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let mac: PairedMac
    public let createdAt: Date
    public var state: LotState
    public var resources: [LotResource]
    public var totalByteCount: Int64 { resources.reduce(0) { $0 + $1.resource.byteCount } }
    public init(id: UUID = UUID(), mac: PairedMac, resources: [MediaResource], createdAt: Date = .now, state: LotState = .awaitingApproval) {
        self.id = id; self.mac = mac; self.createdAt = createdAt; self.state = state; self.resources = resources.map { LotResource(resource: $0) }
    }
}

public struct TransferPayload: Sendable {
    public let resource: MediaResource
    public let data: Data
    public init(resource: MediaResource, data: Data) { self.resource = resource; self.data = data }
}

public enum ArchiveAcknowledgement: Equatable, Sendable {
    case verified(hash: String, byteCount: Int64, mediaType: MediaType, location: String, duplicate: Bool)
    case rejected(reason: String)
}

public enum PhotoLibraryError: Error, Equatable { case unavailable(String), failed(String) }
public enum ArchiveError: Error, Equatable { case unapprovedLot, iCloudDownloadDeclined, unpairedMac, acknowledgementMismatch, transport(String) }
public enum ReceptionError: Error, Equatable { case folderUnavailable(String), invalidPayload, verificationFailed }

public protocol ResourceHasher: Sendable {
    func hash(_ data: Data) -> String
}

public struct SHA256ResourceHasher: ResourceHasher {
    public init() {}
    public func hash(_ data: Data) -> String {
        #if canImport(CryptoKit)
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        #else
        return data.base64EncodedString()
        #endif
    }
}

public protocol PhotoLibrary: Sendable {
    func payload(for resource: MediaResource, allowNetworkAccess: Bool) async throws -> TransferPayload
    func delete(resources: [MediaResource]) async -> DeletionResult
}
public protocol LocalTransport: Sendable {
    func send(_ payload: TransferPayload, lotID: UUID, to mac: PairedMac) async throws -> ArchiveAcknowledgement
}
public protocol ArchiveCatalog: Sendable {
    func record(_ entry: ArchiveEntry) async
    func contains(hash: String) async -> Bool
}
public protocol LotStore: Sendable {
    func save(_ lot: TransferLot) async
    func lot(id: UUID) async -> TransferLot?
}

public struct ArchiveEntry: Codable, Equatable, Sendable {
    public let lotID: UUID; public let resourceID: String; public let hash: String; public let archivedAt: Date; public let macLocation: String
    public init(lotID: UUID, resourceID: String, hash: String, archivedAt: Date = .now, macLocation: String) { self.lotID = lotID; self.resourceID = resourceID; self.hash = hash; self.archivedAt = archivedAt; self.macLocation = macLocation }
}

/// A receipt is eligible for cleanup only when it was issued after the complete archive flow.
/// `isVerifiedArchive` prevents a partial or manually constructed receipt from enabling cleanup.
public struct ArchiveReceipt: Identifiable, Equatable, Sendable {
    public let lotID: UUID; public let resources: [LotResource]; public let isVerifiedArchive: Bool
    public var id: UUID { lotID }
    public var verifiedResources: [LotResource] { resources.filter { $0.state == .sent || $0.state == .omitted } }
    public var canProposeCleanup: Bool { isVerifiedArchive && !verifiedResources.isEmpty }
    public init(lotID: UUID, resources: [LotResource], isVerifiedArchive: Bool) {
        self.lotID = lotID; self.resources = resources; self.isVerifiedArchive = isVerifiedArchive
    }
}

public struct DeletionResult: Equatable, Sendable {
    public let deletedIDs: Set<String>; public let failed: [String: String]
    public init(deletedIDs: Set<String>, failed: [String: String] = [:]) { self.deletedIDs = deletedIDs; self.failed = failed }
}

public struct CleanupProposal: Equatable, Sendable {
    public let lotID: UUID; public let resources: [LotResource]; public let byteCount: Int64
    public static let recentlyDeletedExplanation = "Los recursos eliminados permanecen hasta 30 días en Eliminado recientemente; el espacio no se libera necesariamente de inmediato."
}

public actor ArchiveCoordinator {
    private let photoLibrary: PhotoLibrary; private let transport: LocalTransport; private let catalog: ArchiveCatalog; private let store: LotStore
    public init(photoLibrary: PhotoLibrary, transport: LocalTransport, catalog: ArchiveCatalog, store: LotStore) { self.photoLibrary = photoLibrary; self.transport = transport; self.catalog = catalog; self.store = store }

    /// The product integration seam. It is safe to call again after interruption: acknowledged resources are never sent twice.
    public func archive(lot: TransferLot, approved: Bool, confirmICloudDownload: @Sendable (Int, Int64) async -> Bool) async throws -> ArchiveReceipt? {
        guard approved else { throw ArchiveError.unapprovedLot }
        guard lot.mac.publicIdentity.isEmpty == false else { throw ArchiveError.unpairedMac }
        var current = await store.lot(id: lot.id) ?? lot
        let remote = current.resources.filter { $0.state == .pending && $0.resource.isRemoteICloudResource }
        if !remote.isEmpty {
            let approvedDownload = await confirmICloudDownload(remote.count, remote.reduce(0) { $0 + $1.resource.byteCount })
            guard approvedDownload else { throw ArchiveError.iCloudDownloadDeclined }
        }
        guard current.mac.isReachable else { current.state = .pending; await store.save(current); return nil }
        current.state = .transferring; await store.save(current)
        for index in current.resources.indices where current.resources[index].state == .pending || current.resources[index].state == .failed {
            let resource = current.resources[index].resource
            do {
                let payload = try await photoLibrary.payload(for: resource, allowNetworkAccess: resource.isRemoteICloudResource)
                let acknowledgement = try await transport.send(payload, lotID: current.id, to: current.mac)
                guard case let .verified(hash, bytes, type, location, duplicate) = acknowledgement,
                      hash == resource.hash, bytes == resource.byteCount, type == resource.mediaType else { throw ArchiveError.acknowledgementMismatch }
                current.resources[index].state = duplicate ? .omitted : .sent
                current.resources[index].macLocation = location
                await catalog.record(ArchiveEntry(lotID: current.id, resourceID: resource.id, hash: hash, macLocation: location))
            } catch let error as PhotoLibraryError {
                if case .unavailable(let reason) = error { current.resources[index].state = .unavailable; current.resources[index].failureDescription = reason }
                else { current.resources[index].state = .failed; current.resources[index].failureDescription = String(describing: error) }
            } catch {
                current.resources[index].state = .failed; current.resources[index].failureDescription = String(describing: error)
            }
            await store.save(current)
        }
        current.state = current.resources.contains(where: { $0.state == .pending || $0.state == .failed }) ? .pending : .verified
        await store.save(current)
        return current.state == .verified ? ArchiveReceipt(lotID: current.id, resources: current.resources, isVerifiedArchive: true) : nil
    }

    public func cleanupProposal(for receipt: ArchiveReceipt, excluding excludedIDs: Set<String>) -> CleanupProposal? {
        guard receipt.canProposeCleanup else { return nil }
        let selected = receipt.verifiedResources.filter { !excludedIDs.contains($0.id) }
        guard !selected.isEmpty else { return nil }
        return CleanupProposal(lotID: receipt.lotID, resources: selected, byteCount: selected.reduce(0) { $0 + $1.resource.byteCount })
    }
    public func delete(_ proposal: CleanupProposal) async -> DeletionResult { await photoLibrary.delete(resources: proposal.resources.map(\.resource)) }
}

public enum SuggestedLotGrouping: Sendable { case month, mediaType, sizeRange }

public struct SuggestedLot: Identifiable, Equatable, Sendable {
    public let id: String
    public let label: String
    public let resources: [MediaResource]
    public var totalByteCount: Int64 { resources.reduce(0) { $0 + $1.byteCount } }
    public init(id: String, label: String, resources: [MediaResource]) { self.id = id; self.label = label; self.resources = resources }
}

public struct CandidateRanking {
    public init() {}
    public func candidates(from resources: [MediaResource], now: Date = .now, includeFavorites: Bool = false, includeRecent: Bool = false) -> [MediaResource] {
        let cutoff = Calendar.current.date(byAdding: .day, value: -90, to: now)!
        return resources.filter { resource in
            (includeFavorites || !resource.isFavorite) && (includeRecent || (resource.captureDate ?? .distantPast) < cutoff)
        }.sorted { score($0, now: now) > score($1, now: now) }
    }
    public func groupedByMonth(_ resources: [MediaResource]) -> [String: [MediaResource]] {
        Dictionary(grouping: resources) { resource in
            guard let date = resource.captureDate else { return "Sin fecha" }
            return date.formatted(.dateTime.year().month())
        }
    }
    public func suggestedLots(from resources: [MediaResource], grouping: SuggestedLotGrouping, now: Date = .now) -> [SuggestedLot] {
        let candidates = candidates(from: resources, now: now)
        let groups: [String: [MediaResource]]
        switch grouping {
        case .month:
            groups = groupedByMonth(candidates)
        case .mediaType:
            groups = Dictionary(grouping: candidates) { $0.mediaType.rawValue }
        case .sizeRange:
            groups = Dictionary(grouping: candidates) { resource in
                switch resource.byteCount {
                case ..<100_000_000: return "Menos de 100 MB"
                case ..<1_000_000_000: return "100 MB a 1 GB"
                default: return "Más de 1 GB"
                }
            }
        }
        return groups.map { SuggestedLot(id: $0.key, label: $0.key, resources: $0.value) }.sorted { $0.label.localizedStandardCompare($1.label) == .orderedAscending }
    }
    private func score(_ resource: MediaResource, now: Date) -> Double {
        let age = max(0, now.timeIntervalSince(resource.captureDate ?? .distantPast) / 86_400)
        let typeWeight: Double = resource.mediaType == .video ? 2 : resource.mediaType == .livePhoto ? 1.5 : 1
        return Double(resource.byteCount) * typeWeight * (1 + age / 365)
    }
}

public struct ReceptionFolder {
    public init() {}
    public func destination(root: URL, resource: MediaResource, receivedAt: Date = .now, existingNames: Set<String> = []) -> URL {
        let date = resource.captureDate ?? receivedAt
        let components = Calendar.current.dateComponents([.year, .month], from: date)
        let folder = root.appending(path: String(components.year!)).appending(path: String(format: "%02d", components.month!))
        let name = uniqueName(resource.originalName, existingNames: existingNames)
        return folder.appending(path: name)
    }
    public func uniqueName(_ name: String, existingNames: Set<String>) -> String {
        guard existingNames.contains(name) else { return name }
        let url = URL(fileURLWithPath: name); let stem = url.deletingPathExtension().lastPathComponent; let ext = url.pathExtension
        var number = 2
        while existingNames.contains("\(stem) (\(number))\(ext.isEmpty ? "" : ".\(ext)")") { number += 1 }
        return "\(stem) (\(number))\(ext.isEmpty ? "" : ".\(ext)")"
    }
}
