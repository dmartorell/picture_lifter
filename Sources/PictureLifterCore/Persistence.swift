import Foundation

/// Disk-backed receiver for a Mac receptor. Actor isolation serializes receipt so only one resource
/// is written at a time; acknowledgement records make retries idempotent across app launches.
public actor MacReceptionStore {
    private struct ReceiptRecord: Codable, Sendable {
        let lotID: UUID
        let resourceID: String
        let hash: String
        let byteCount: Int64
        let mediaType: MediaType
        let archivedAt: Date
        let location: String
    }

    private let root: URL
    private let indexURL: URL
    private let hasher: any ResourceHasher
    private let fileManager: FileManager

    public init(root: URL, indexURL: URL? = nil, hasher: any ResourceHasher = SHA256ResourceHasher(), fileManager: FileManager = .default) {
        self.root = root
        self.indexURL = indexURL ?? root.appending(path: ".picture-lifter-catalog.json")
        self.hasher = hasher
        self.fileManager = fileManager
    }

    /// Verifies content before it enters the Catálogo de archivo and returns the same acknowledgement for retries.
    public func receive(_ payload: TransferPayload, lotID: UUID, receivedAt: Date = .now) throws -> ArchiveAcknowledgement {
        let resource = payload.resource
        guard Int64(payload.data.count) == resource.byteCount,
              hasher.hash(payload.data) == resource.hash else { throw ReceptionError.verificationFailed }

        let records = loadIndex()
        if let record = records[resource.hash] {
            guard record.byteCount == resource.byteCount, record.mediaType == resource.mediaType else { throw ReceptionError.invalidPayload }
            return .verified(hash: resource.hash, byteCount: record.byteCount, mediaType: record.mediaType, location: record.location, duplicate: true)
        }

        let destination: URL
        do {
            let folder = ReceptionFolder().destination(root: root, resource: resource, receivedAt: receivedAt).deletingLastPathComponent()
            try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
            let names = Set((try? fileManager.contentsOfDirectory(atPath: folder.path)) ?? [])
            destination = ReceptionFolder().destination(root: root, resource: resource, receivedAt: receivedAt, existingNames: names)
            try payload.data.write(to: destination, options: .withoutOverwriting)
        } catch {
            throw ReceptionError.folderUnavailable(error.localizedDescription)
        }

        var updated = records
        updated[resource.hash] = ReceiptRecord(
            lotID: lotID,
            resourceID: resource.id,
            hash: resource.hash,
            byteCount: resource.byteCount,
            mediaType: resource.mediaType,
            archivedAt: receivedAt,
            location: destination.path
        )
        persistIndex(updated)
        return .verified(hash: resource.hash, byteCount: resource.byteCount, mediaType: resource.mediaType, location: destination.path, duplicate: false)
    }

    /// The Mac's Catálogo de archivo, including the original lote and reception date.
    public func catalogEntries() -> [ArchiveEntry] {
        loadIndex().values.map {
            ArchiveEntry(lotID: $0.lotID, resourceID: $0.resourceID, hash: $0.hash, archivedAt: $0.archivedAt, macLocation: $0.location)
        }.sorted { $0.archivedAt < $1.archivedAt }
    }

    private func loadIndex() -> [String: ReceiptRecord] {
        guard let data = try? Data(contentsOf: indexURL) else { return [:] }
        return (try? JSONDecoder().decode([String: ReceiptRecord].self, from: data)) ?? [:]
    }

    private func persistIndex(_ records: [String: ReceiptRecord]) {
        guard let data = try? JSONEncoder().encode(records) else { return }
        try? data.write(to: indexURL, options: .atomic)
    }
}

/// Durable sender state. Save after every acknowledgement so a later call to `archive` resumes safely.
public actor JSONFileLotStore: LotStore {
    private let fileURL: URL
    public init(fileURL: URL) { self.fileURL = fileURL }
    public func save(_ lot: TransferLot) async {
        var all = load()
        all[lot.id.uuidString] = lot
        persist(all)
    }
    public func lot(id: UUID) async -> TransferLot? { load()[id.uuidString] }
    private func load() -> [String: TransferLot] {
        guard let data = try? Data(contentsOf: fileURL) else { return [:] }
        return (try? JSONDecoder().decode([String: TransferLot].self, from: data)) ?? [:]
    }
    private func persist(_ lots: [String: TransferLot]) {
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let data = try? JSONEncoder().encode(lots) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}

/// The receiver's Catálogo de archivo. Hash lookup makes duplicate receipt acknowledgements idempotent.
public actor JSONFileArchiveCatalog: ArchiveCatalog {
    private let fileURL: URL
    public init(fileURL: URL) { self.fileURL = fileURL }
    public func record(_ entry: ArchiveEntry) async {
        var entries = load()
        guard !entries.contains(where: { $0.hash == entry.hash }) else { return }
        entries.append(entry); persist(entries)
    }
    public func contains(hash: String) async -> Bool { load().contains { $0.hash == hash } }
    public func all() -> [ArchiveEntry] { load() }
    private func load() -> [ArchiveEntry] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        return (try? JSONDecoder().decode([ArchiveEntry].self, from: data)) ?? []
    }
    private func persist(_ entries: [ArchiveEntry]) {
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let data = try? JSONEncoder().encode(entries) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
