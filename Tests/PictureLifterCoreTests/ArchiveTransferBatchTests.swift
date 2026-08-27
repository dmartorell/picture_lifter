import Foundation
import XCTest
@testable import PictureLifterCore

final class ArchiveTransferBatchTests: XCTestCase {
    func testArchiveFetchesTransfersStoresVerifiesCatalogsAndCompletesBatch() async throws {
        let resource = MediaResource(
            id: "photo-1",
            originalName: "IMG_0001.HEIC",
            mediaType: .image,
            byteCount: 3,
            captureDate: nil,
            hash: "simulated-hash"
        )
        let receiver = MacReceiver(id: "mac-1", name: "Mac del salón")
        let batch = TransferBatch(id: "batch-1", receiver: receiver, resources: [resource])
        let ledger = ArchiveLedger()
        let useCase = ArchiveTransferBatchUseCase(
            photoLibrary: SimulatedPhotoLibrary(data: Data([1, 2, 3]), ledger: ledger),
            transport: SimulatedTransport(ledger: ledger),
            storage: SimulatedStorage(ledger: ledger),
            verifier: SimulatedVerifier(ledger: ledger),
            catalog: SimulatedArchiveCatalog(ledger: ledger)
        )

        let completion = try await useCase.archive(batch)

        XCTAssertEqual(completion.transferBatch.status, .verifiedArchive)
        XCTAssertEqual(completion.verifiedArchive.batchID, "batch-1")
        XCTAssertEqual(completion.verifiedArchive.resources, [
            VerifiedResource(resource: resource, archiveLocation: "/archive/IMG_0001.HEIC")
        ])
        let events = await ledger.events
        XCTAssertEqual(events, ["fetch", "transfer", "store", "verify", "catalog"])
    }
}

private actor ArchiveLedger {
    private(set) var events: [String] = []

    func record(_ event: String) {
        events.append(event)
    }
}

private struct SimulatedPhotoLibrary: PhotoLibraryAdapter {
    let data: Data
    let ledger: ArchiveLedger

    func fetch(_ resource: MediaResource) async throws -> ArchivedPayload {
        await ledger.record("fetch")
        return ArchivedPayload(resource: resource, data: data)
    }
}

private struct SimulatedTransport: TransferTransportAdapter {
    let ledger: ArchiveLedger

    func transfer(
        _ payload: ArchivedPayload,
        batchID: String,
        to receiver: MacReceiver
    ) async throws -> ReceivedPayload {
        await ledger.record("transfer")
        return ReceivedPayload(payload: payload)
    }
}

private struct SimulatedStorage: ArchiveStorageAdapter {
    let ledger: ArchiveLedger

    func store(_ payload: ReceivedPayload) async throws -> StoredArchive {
        await ledger.record("store")
        return StoredArchive(
            receivedPayload: payload,
            location: "/archive/\(payload.payload.resource.originalName)"
        )
    }
}

private struct SimulatedVerifier: ArchiveVerifier {
    let ledger: ArchiveLedger

    func verify(_ archive: StoredArchive, against payload: ArchivedPayload) async throws -> VerifiedResource {
        await ledger.record("verify")
        XCTAssertEqual(archive.receivedPayload.payload.resource, payload.resource)
        XCTAssertEqual(Int64(archive.receivedPayload.payload.data.count), payload.resource.byteCount)
        return VerifiedResource(resource: payload.resource, archiveLocation: archive.location)
    }
}

private struct SimulatedArchiveCatalog: ArchiveCatalogAdapter {
    let ledger: ArchiveLedger

    func record(_ archive: VerifiedArchive) async throws {
        await ledger.record("catalog")
    }
}
