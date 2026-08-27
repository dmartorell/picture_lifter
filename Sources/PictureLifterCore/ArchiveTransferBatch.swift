import Foundation

public struct ArchivedPayload: Sendable, Equatable {
    public let resource: MediaResource
    public let data: Data

    public init(resource: MediaResource, data: Data) {
        self.resource = resource
        self.data = data
    }
}

public struct ReceivedPayload: Sendable, Equatable {
    public let payload: ArchivedPayload

    public init(payload: ArchivedPayload) {
        self.payload = payload
    }
}

public struct StoredArchive: Sendable, Equatable {
    public let receivedPayload: ReceivedPayload
    public let location: String

    public init(receivedPayload: ReceivedPayload, location: String) {
        self.receivedPayload = receivedPayload
        self.location = location
    }
}

public struct VerifiedResource: Sendable, Equatable {
    public let resource: MediaResource
    public let archiveLocation: String

    public init(resource: MediaResource, archiveLocation: String) {
        self.resource = resource
        self.archiveLocation = archiveLocation
    }
}

/// The durable Mac-side record of a completed, hash/size/type-checked transfer batch.
public struct VerifiedArchive: Sendable, Equatable {
    public let batchID: String
    public let receiver: MacReceiver
    public let resources: [VerifiedResource]

    public init(batchID: String, receiver: MacReceiver, resources: [VerifiedResource]) {
        self.batchID = batchID
        self.receiver = receiver
        self.resources = resources
    }
}

public struct ArchiveCompletion: Sendable, Equatable {
    public let transferBatch: TransferBatch
    public let verifiedArchive: VerifiedArchive

    public init(transferBatch: TransferBatch, verifiedArchive: VerifiedArchive) {
        self.transferBatch = transferBatch
        self.verifiedArchive = verifiedArchive
    }
}

public protocol PhotoLibraryAdapter: Sendable {
    func fetch(_ resource: MediaResource) async throws -> ArchivedPayload
}

public protocol TransferTransportAdapter: Sendable {
    func transfer(
        _ payload: ArchivedPayload,
        batchID: String,
        to receiver: MacReceiver
    ) async throws -> ReceivedPayload
}

public protocol ArchiveStorageAdapter: Sendable {
    func store(_ payload: ReceivedPayload) async throws -> StoredArchive
}

public protocol ArchiveVerifier: Sendable {
    func verify(_ archive: StoredArchive, against payload: ArchivedPayload) async throws -> VerifiedResource
}

public protocol ArchiveCatalogAdapter: Sendable {
    func record(_ archive: VerifiedArchive) async throws
}

/// Coordinates the external boundaries needed to archive one transfer batch.
public struct ArchiveTransferBatchUseCase: Sendable {
    private let photoLibrary: any PhotoLibraryAdapter
    private let transport: any TransferTransportAdapter
    private let storage: any ArchiveStorageAdapter
    private let verifier: any ArchiveVerifier
    private let catalog: any ArchiveCatalogAdapter

    public init(
        photoLibrary: any PhotoLibraryAdapter,
        transport: any TransferTransportAdapter,
        storage: any ArchiveStorageAdapter,
        verifier: any ArchiveVerifier,
        catalog: any ArchiveCatalogAdapter
    ) {
        self.photoLibrary = photoLibrary
        self.transport = transport
        self.storage = storage
        self.verifier = verifier
        self.catalog = catalog
    }

    public func archive(_ transferBatch: TransferBatch) async throws -> ArchiveCompletion {
        var verifiedResources: [VerifiedResource] = []

        for resource in transferBatch.resources {
            let payload = try await photoLibrary.fetch(resource)
            let receivedPayload = try await transport.transfer(
                payload,
                batchID: transferBatch.id,
                to: transferBatch.receiver
            )
            let storedArchive = try await storage.store(receivedPayload)
            let verifiedResource = try await verifier.verify(storedArchive, against: payload)
            verifiedResources.append(verifiedResource)
        }

        let verifiedArchive = VerifiedArchive(
            batchID: transferBatch.id,
            receiver: transferBatch.receiver,
            resources: verifiedResources
        )
        try await catalog.record(verifiedArchive)

        return ArchiveCompletion(
            transferBatch: transferBatch.markedAsVerifiedArchive(),
            verifiedArchive: verifiedArchive
        )
    }
}
