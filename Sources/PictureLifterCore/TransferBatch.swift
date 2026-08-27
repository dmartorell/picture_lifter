import Foundation

/// A media item selected from the system photo library for a transfer batch.
public struct MediaResource: Sendable, Equatable {
    public let id: String
    public let originalFilename: String
    public let mediaType: String
    public let byteCount: Int
    public let contentHash: String

    public init(
        id: String,
        originalFilename: String,
        mediaType: String,
        byteCount: Int,
        contentHash: String
    ) {
        self.id = id
        self.originalFilename = originalFilename
        self.mediaType = mediaType
        self.byteCount = byteCount
        self.contentHash = contentHash
    }
}

/// The paired Mac that receives a transfer batch.
public struct MacReceiver: Sendable, Equatable {
    public let id: String
    public let name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

public enum TransferBatchStatus: Sendable, Equatable {
    case pending
    case verifiedArchive
}

/// A set of media resources sent to exactly one Mac receiver.
public struct TransferBatch: Sendable, Equatable {
    public let id: String
    public let receiver: MacReceiver
    public let resources: [MediaResource]
    public let status: TransferBatchStatus

    public init(
        id: String,
        receiver: MacReceiver,
        resources: [MediaResource],
        status: TransferBatchStatus = .pending
    ) {
        self.id = id
        self.receiver = receiver
        self.resources = resources
        self.status = status
    }

    public func markedAsVerifiedArchive() -> TransferBatch {
        TransferBatch(id: id, receiver: receiver, resources: resources, status: .verifiedArchive)
    }
}
