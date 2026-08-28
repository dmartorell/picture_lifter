import Foundation
import Testing
@testable import PictureLifterCore
@testable import PictureLifterUI

private actor TestLibrary: PhotoLibrary {
    var unavailable: Set<String> = []; var deleted: Set<String> = []
    func payload(for resource: MediaResource, allowNetworkAccess: Bool) async throws -> TransferPayload {
        if unavailable.contains(resource.id) { throw PhotoLibraryError.unavailable("Ya no está autorizado") }
        #expect(!resource.isRemoteICloudResource || allowNetworkAccess)
        return TransferPayload(resource: resource, data: Data(resource.id.utf8))
    }
    func delete(resources: [MediaResource]) async -> DeletionResult { let ids = Set(resources.map(\.id)); deleted.formUnion(ids); return DeletionResult(deletedIDs: ids) }
    func makeUnavailable(_ id: String) { unavailable.insert(id) }
}
private actor TestCatalog: ArchiveCatalog {
    var entries: [ArchiveEntry] = []
    func record(_ entry: ArchiveEntry) async { entries.append(entry) }
    func contains(hash: String) async -> Bool { entries.contains { $0.hash == hash } }
}
private actor PartialDeleteLibrary: PhotoLibrary {
    func payload(for resource: MediaResource, allowNetworkAccess: Bool) async throws -> TransferPayload {
        TransferPayload(resource: resource, data: Data(resource.id.utf8))
    }
    func delete(resources: [MediaResource]) async -> DeletionResult {
        DeletionResult(deletedIDs: Set(resources.prefix(1).map(\.id)), failed: [resources.last!.id: "Sin autorización"])
    }
}
private actor TestStore: LotStore {
    var lots: [UUID: TransferLot] = [:]
    func save(_ lot: TransferLot) async { lots[lot.id] = lot }
    func lot(id: UUID) async -> TransferLot? { lots[id] }
}
private actor TestTransport: LocalTransport {
    var sent: [String] = []; var reject = false
    func send(_ payload: TransferPayload, lotID: UUID, to mac: PairedMac) async throws -> ArchiveAcknowledgement {
        sent.append(payload.resource.id)
        if reject { return .rejected(reason: "disk full") }
        return .verified(hash: payload.resource.hash, byteCount: payload.resource.byteCount, mediaType: payload.resource.mediaType, location: "/archive/2020/\(payload.resource.originalName)", duplicate: false)
    }
}

private func resource(_ id: String, date: Date = .distantPast, bytes: Int64 = 100, type: MediaType = .image, favorite: Bool = false, remote: Bool = false, hash: String? = nil) -> MediaResource {
    MediaResource(id: id, originalName: "\(id).jpg", mediaType: type, byteCount: bytes, captureDate: date, isFavorite: favorite, isRemoteICloudResource: remote, hash: hash ?? "hash-\(id)")
}
private func mac(reachable: Bool = true) -> PairedMac { PairedMac(id: "mac", name: "Mac de casa", publicIdentity: "identity", isReachable: reachable) }

@Test("archivar un lote verifies, catalogs, and only then enables cleanup")
func archiveLotCreatesReceipt() async throws {
    let library = TestLibrary(), transport = TestTransport(), catalog = TestCatalog(), store = TestStore()
    let coordinator = ArchiveCoordinator(photoLibrary: library, transport: transport, catalog: catalog, store: store)
    let lot = TransferLot(mac: mac(), resources: [resource("a"), resource("b")])
    let receipt = try await coordinator.archive(lot: lot, approved: true) { _, _ in true }
    #expect(receipt?.canProposeCleanup == true)
    #expect(receipt?.verifiedResources.count == 2)
    #expect(await catalog.entries.count == 2)
    #expect(await transport.sent == ["a", "b"])
    let proposal = await coordinator.cleanupProposal(for: receipt!, excluding: ["b"])
    #expect(proposal?.resources.map(\.id) == ["a"])
    #expect(proposal?.byteCount == 100)
    #expect(CleanupProposal.recentlyDeletedExplanation.contains("30 días"))
}

@Test("remote iCloud resources require explicit download approval")
func iCloudConfirmationPreventsTransfer() async throws {
    let transport = TestTransport()
    let coordinator = ArchiveCoordinator(photoLibrary: TestLibrary(), transport: transport, catalog: TestCatalog(), store: TestStore())
    let lot = TransferLot(mac: mac(), resources: [resource("cloud", bytes: 400, remote: true)])
    await #expect(throws: ArchiveError.iCloudDownloadDeclined) { try await coordinator.archive(lot: lot, approved: true) { count, bytes in count == 0 && bytes == 0 } }
    #expect(await transport.sent.isEmpty)
}

@Test("unavailable resources do not block verified resources and resume never duplicates receipts")
func unavailableAndResume() async throws {
    let library = TestLibrary(); await library.makeUnavailable("gone")
    let transport = TestTransport(), catalog = TestCatalog(), store = TestStore()
    let coordinator = ArchiveCoordinator(photoLibrary: library, transport: transport, catalog: catalog, store: store)
    let lot = TransferLot(mac: mac(), resources: [resource("good"), resource("gone")])
    let first = try await coordinator.archive(lot: lot, approved: true) { _, _ in true }
    #expect(first?.resources.first(where: { $0.id == "gone" })?.state == .unavailable)
    _ = try await coordinator.archive(lot: lot, approved: true) { _, _ in true }
    #expect(await transport.sent == ["good"])
}

@Test("unreachable paired Mac preserves a pending lot")
func offlineMacWaits() async throws {
    let store = TestStore()
    let coordinator = ArchiveCoordinator(photoLibrary: TestLibrary(), transport: TestTransport(), catalog: TestCatalog(), store: store)
    let lot = TransferLot(mac: mac(reachable: false), resources: [resource("a")])
    #expect(try await coordinator.archive(lot: lot, approved: true) { _, _ in true } == nil)
    #expect(await store.lot(id: lot.id)?.state == .pending)
}

@Test("QR pairing persists trusted identity, supports short-code fallback, rename, and revocation")
func pairingIdentityContract() async throws {
    let fileURL = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).json")
    defer { try? FileManager.default.removeItem(at: fileURL) }
    let secrets = InMemoryPairingSecretStore()
    let invitation = PairingInvitation(macID: "mac", macName: "Studio", publicIdentity: "key", sharedSecret: Data(repeating: 7, count: 32))
    let qrInvitation = try PairingInvitation(qrPayload: invitation.qrPayload())
    let book = PairingBook(store: JSONFilePairingStore(fileURL: fileURL), secrets: secrets)
    _ = try await book.pair(qrInvitation)
    #expect(await book.discovered(id: "mac", identity: "other", reachable: true) == nil)
    #expect(await book.trustedSecret(for: "mac") == invitation.sharedSecret)
    await book.rename(id: "mac", to: "Archivo")
    #expect(await book.all().first?.name == "Archivo")
    let reloaded = PairingBook(store: JSONFilePairingStore(fileURL: fileURL), secrets: secrets)
    #expect(await reloaded.all().first?.name == "Archivo")
    await book.revoke(id: "mac")
    #expect(await book.all().isEmpty)

    let shortBook = PairingBook()
    _ = try await shortBook.pair(shortCode: invitation.shortCode, invitations: [invitation])
    #expect(await shortBook.all().count == 1)
}

@Test("secure envelopes authenticate ciphertext and Bonjour only exposes trusted Macs")
func secureEnvelopeAndBonjourContract() async throws {
    let secret = Data(repeating: 8, count: 32)
    let invitation = PairingInvitation(macID: "mac", macName: "Studio", publicIdentity: "identity", sharedSecret: secret)
    let book = PairingBook()
    _ = try await book.pair(invitation)
    let envelope = try SecureTransferEnvelope.seal(Data("resource".utf8), resourceID: "asset", receiverID: "mac", secret: secret)
    #expect(try envelope.open(secret: secret) == Data("resource".utf8))
    var tampered = envelope
    tampered = SecureTransferEnvelope(receiverID: tampered.receiverID, resourceID: tampered.resourceID, encryptedPayload: tampered.encryptedPayload.dropLast() + Data([0]))
    #expect(throws: PairingError.authenticationFailed) { try tampered.open(secret: secret) }
    #expect(await book.discovered(BonjourMacEndpoint(macID: "mac", publicIdentity: "identity", host: "studio.local", port: 443))?.isReachable == true)
    #expect(await book.discovered(BonjourMacEndpoint(macID: "unknown", publicIdentity: "identity", host: nil, port: nil)) == nil)
    await book.updateDiscovery([])
    #expect(await book.all().first?.isReachable == false)
}

@Test("candidate ranking excludes favorites and newest ninety days by default")
func candidatesExcludeProtectedResources() {
    let now = Date(timeIntervalSinceReferenceDate: 1_000_000_000)
    let old = now.addingTimeInterval(-91 * 86_400)
    let recent = now.addingTimeInterval(-10 * 86_400)
    let candidates = CandidateRanking().candidates(from: [resource("favorite", date: old, favorite: true), resource("recent", date: recent, bytes: 9_999), resource("video", date: old, bytes: 500, type: .video), resource("small", date: old, bytes: 100)], now: now)
    #expect(candidates.map(\.id) == ["video", "small"])
}

@Test("suggested lots group only protected-default-excluded candidates")
func suggestedLotsContract() {
    let now = Date(timeIntervalSinceReferenceDate: 1_000_000_000)
    let old = now.addingTimeInterval(-91 * 86_400)
    let lots = CandidateRanking().suggestedLots(from: [
        resource("old-image", date: old, bytes: 1),
        resource("old-video", date: old, bytes: 2, type: .video),
        resource("favorite", date: old, favorite: true),
        resource("recent", date: now.addingTimeInterval(-1))
    ], grouping: .mediaType, now: now)
    #expect(lots.flatMap(\.resources).map(\.id).sorted() == ["old-image", "old-video"])
}

@Test("reception destination uses capture month, fallback, and collision suffixes")
func receptionFolderContract() {
    let root = URL(fileURLWithPath: "/Archive")
    let date = Date(timeIntervalSinceReferenceDate: 0)
    let result = ReceptionFolder().destination(root: root, resource: resource("a", date: date), existingNames: ["a.jpg"])
    #expect(result.path.hasSuffix("/2001/01/a (2).jpg"))
}

@Test("Mac receptor verifies bytes and hash, persists acknowledgement, and avoids duplicate copies")
func macReceptionVerifiesAndResumes() async throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let bytes = Data("original bytes".utf8)
    let digest = SHA256ResourceHasher().hash(bytes)
    let item = MediaResource(id: "a", originalName: "a.jpg", mediaType: .image, byteCount: Int64(bytes.count), captureDate: Date(timeIntervalSinceReferenceDate: 0), hash: digest)
    let receiver = MacReceptionStore(root: root)
    let lotID = UUID()
    let first = try await receiver.receive(TransferPayload(resource: item, data: bytes), lotID: lotID)
    let second = try await receiver.receive(TransferPayload(resource: item, data: bytes), lotID: UUID())
    guard case let .verified(_, _, _, location, duplicate) = first else { Issue.record("Expected verification"); return }
    #expect(location.hasSuffix("/2001/01/a.jpg"))
    #expect(duplicate == false)
    guard case let .verified(_, _, _, secondLocation, duplicate) = second else { Issue.record("Expected duplicate acknowledgement"); return }
    #expect(duplicate == true)
    #expect(secondLocation == location)
    #expect(FileManager.default.fileExists(atPath: location))
    let catalog = await receiver.catalogEntries()
    #expect(catalog.count == 1)
    #expect(catalog[0].lotID == lotID)
    #expect(catalog[0].resourceID == "a")
    #expect(catalog[0].hash == digest)
    #expect(catalog[0].macLocation == location)
}

@Test("Mac receptor organizes collisions and undated resources while retaining catalog data")
func macReceptionOrganizesAndCatalogsResources() async throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let receiver = MacReceptionStore(root: root)
    let captureDate = Date(timeIntervalSinceReferenceDate: 43_200)
    let receivedAt = Date(timeIntervalSinceReferenceDate: 34_646_400)
    let firstData = Data("one".utf8)
    let secondData = Data("two".utf8)
    let undatedData = Data("three".utf8)
    let resources = [
        MediaResource(id: "one", originalName: "IMG_0001.HEIC", mediaType: .image, byteCount: Int64(firstData.count), captureDate: captureDate, hash: SHA256ResourceHasher().hash(firstData)),
        MediaResource(id: "two", originalName: "IMG_0001.HEIC", mediaType: .image, byteCount: Int64(secondData.count), captureDate: captureDate, hash: SHA256ResourceHasher().hash(secondData)),
        MediaResource(id: "three", originalName: "IMG_0002.HEIC", mediaType: .image, byteCount: Int64(undatedData.count), captureDate: nil, hash: SHA256ResourceHasher().hash(undatedData))
    ]
    let lotID = UUID()

    let acknowledgements = try [
        await receiver.receive(TransferPayload(resource: resources[0], data: firstData), lotID: lotID, receivedAt: receivedAt),
        await receiver.receive(TransferPayload(resource: resources[1], data: secondData), lotID: lotID, receivedAt: receivedAt),
        await receiver.receive(TransferPayload(resource: resources[2], data: undatedData), lotID: lotID, receivedAt: receivedAt)
    ]
    let locations = acknowledgements.compactMap { acknowledgement -> String? in
        guard case let .verified(_, _, _, location, _) = acknowledgement else { return nil }
        return location
    }

    #expect(locations[0].hasSuffix("/2001/01/IMG_0001.HEIC"))
    #expect(locations[1].hasSuffix("/2001/01/IMG_0001 (2).HEIC"))
    #expect(locations[2].hasSuffix("/2002/02/IMG_0002.HEIC"))
    let catalog = await receiver.catalogEntries().sorted { $0.resourceID < $1.resourceID }
    #expect(catalog.map(\.lotID) == [lotID, lotID, lotID])
    #expect(catalog.map(\.resourceID) == ["one", "three", "two"])
    #expect(catalog.map(\.hash) == [resources[0].hash, resources[2].hash, resources[1].hash])
    #expect(catalog.map(\.archivedAt) == [receivedAt, receivedAt, receivedAt])
    #expect(catalog.map(\.macLocation) == [locations[0], locations[2], locations[1]])
}

@Test("only a verified archive receipt enables cleanup")
func cleanupRequiresVerifiedArchive() async {
    let item = resource("a")
    let receipt = ArchiveReceipt(lotID: UUID(), resources: [LotResource(resource: item, state: .sent)], isVerifiedArchive: false)
    let coordinator = ArchiveCoordinator(photoLibrary: TestLibrary(), transport: TestTransport(), catalog: TestCatalog(), store: TestStore())
    #expect(receipt.canProposeCleanup == false)
    #expect(await coordinator.cleanupProposal(for: receipt, excluding: []) == nil)
}

@MainActor @Test("sender presentation keeps selection reviewable and gates first cleanup warning")
func senderPresentationContract() async {
    let now = Date(timeIntervalSinceReferenceDate: 1_000_000_000)
    let old = now.addingTimeInterval(-91 * 86_400)
    let image = resource("image", date: old)
    let video = resource("video", date: old, type: .video)
    let model = SenderViewModel(resources: [image, video])
    model.toggle(image)
    #expect(model.selection.map(\.id) == ["image"])
    let lots = model.suggestedLots(grouping: .mediaType, now: now)
    model.select(lots.flatMap(\.resources))
    #expect(Set(model.selection.map(\.id)) == ["image", "video"])

    let receipt = ArchiveReceipt(lotID: UUID(), resources: [LotResource(resource: image, state: .sent), LotResource(resource: video, state: .sent)], isVerifiedArchive: true)
    model.receipt = receipt
    model.toggleCleanupExclusion("video")
    let coordinator = ArchiveCoordinator(photoLibrary: PartialDeleteLibrary(), transport: TestTransport(), catalog: TestCatalog(), store: TestStore())
    let excludedProposal = await model.cleanupProposal(with: coordinator)!
    #expect(excludedProposal.resources.map(\.id) == ["image"])
    model.toggleCleanupExclusion("video")
    let proposal = await model.cleanupProposal(with: coordinator)!
    await model.delete(proposal, with: coordinator)
    #expect(model.requiresSingleMacWarning)
    #expect(model.deletionResult == nil)
    model.hasAcceptedSingleMacWarning = true
    await model.delete(proposal, with: coordinator)
    #expect(model.deletionResult?.deletedIDs == ["image"])
    #expect(model.deletionResult?.failed == ["video": "Sin autorización"])
}

@Test("Mac receptor rejects bad data and inaccessible reception folders")
func macReceptionFailureContract() async throws {
    let bytes = Data("original bytes".utf8)
    let digest = SHA256ResourceHasher().hash(bytes)
    let item = MediaResource(id: "a", originalName: "a.jpg", mediaType: .image, byteCount: Int64(bytes.count), captureDate: nil, hash: digest)
    let rootFile = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try bytes.write(to: rootFile)
    defer { try? FileManager.default.removeItem(at: rootFile) }
    let receiver = MacReceptionStore(root: rootFile)
    do {
        _ = try await receiver.receive(TransferPayload(resource: item, data: bytes), lotID: UUID())
        Issue.record("Expected folder access failure")
    } catch let error as ReceptionError {
        guard case .folderUnavailable = error else { Issue.record("Expected folder access failure") ; return }
    }
    let validRoot = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: validRoot) }
    let badReceiver = MacReceptionStore(root: validRoot)
    await #expect(throws: ReceptionError.verificationFailed) { try await badReceiver.receive(TransferPayload(resource: item, data: Data("wrong".utf8)), lotID: UUID()) }
}
