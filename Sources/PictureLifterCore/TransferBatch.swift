import Foundation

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
