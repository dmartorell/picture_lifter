#if os(iOS)
import Foundation
import PhotoKit

/// iPhone-only PhotoKit boundary. The composition root supplies resources whose content hash was
/// calculated while preparing the lot; this adapter never expands the granted Fototeca itself.
public actor PhotoKitLibrary: PhotoLibrary {
    private var assets: [String: PHAsset] = [:]

    public init() {}

    public func authorizationStatus() -> PHAuthorizationStatus {
        PHPhotoLibrary.authorizationStatus(for: .readWrite)
    }

    public func requestAuthorization() async -> PHAuthorizationStatus {
        await withCheckedContinuation { continuation in
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { continuation.resume(returning: $0) }
        }
    }

    public func register(_ asset: PHAsset, as resourceID: String) {
        assets[resourceID] = asset
    }

    public func payload(for resource: MediaResource, allowNetworkAccess: Bool) async throws -> TransferPayload {
        guard let asset = assets[resource.id] else { throw PhotoLibraryError.unavailable("El recurso ya no está autorizado") }
        let candidates = PHAssetResource.assetResources(for: asset)
        let expectedType: PHAssetResourceType = resource.mediaType == .video ? .video : .photo
        guard let source = candidates.first(where: { $0.type == expectedType }) ?? candidates.first else {
            throw PhotoLibraryError.unavailable("El original ya no está disponible")
        }
        let data = try await requestData(source, allowNetworkAccess: allowNetworkAccess)
        return TransferPayload(resource: resource, data: data)
    }

    public func delete(resources: [MediaResource]) async -> DeletionResult {
        let selected = resources.compactMap { assets[$0.id] }
        let selectedIDs = Set(resources.map(\.id))
        guard !selected.isEmpty else {
            return DeletionResult(deletedIDs: [], failed: Dictionary(uniqueKeysWithValues: resources.map { ($0.id, "El recurso ya no está autorizado") }))
        }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.deleteAssets(selected as NSArray)
            }
            let missing = selectedIDs.subtracting(resources.filter { assets[$0.id] != nil }.map(\.id))
            return DeletionResult(deletedIDs: selectedIDs.subtracting(missing), failed: Dictionary(uniqueKeysWithValues: missing.map { ($0, "El recurso ya no está autorizado") }))
        } catch {
            return DeletionResult(deletedIDs: [], failed: Dictionary(uniqueKeysWithValues: selectedIDs.map { ($0, error.localizedDescription) }))
        }
    }

    private func requestData(_ source: PHAssetResource, allowNetworkAccess: Bool) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            let options = PHAssetResourceRequestOptions()
            options.isNetworkAccessAllowed = allowNetworkAccess
            var data = Data()
            PHAssetResourceManager.default().requestData(for: source, options: options, dataReceivedHandler: { data.append($0) }) { error in
                if let error { continuation.resume(throwing: PhotoLibraryError.failed(error.localizedDescription)) }
                else { continuation.resume(returning: data) }
            }
        }
    }
}
#endif
