import PictureLifterCore
import SwiftUI

@main
struct PictureLifterIPhoneApp: App {
    var body: some Scene {
        WindowGroup {
            TransferBatchStatusView(
                transferBatch: TransferBatch(
                    id: "example-batch",
                    receiver: MacReceiver(id: "example-mac", name: "Mac receptor"),
                    resources: [],
                    status: .verifiedArchive
                )
            )
        }
    }
}

private struct TransferBatchStatusView: View {
    let transferBatch: TransferBatch

    var body: some View {
        ContentUnavailableView {
            Label("Archivo verificado", systemImage: "checkmark.icloud")
        } description: {
            Text("El Lote de transferencia para \(transferBatch.receiver.name) está listo para revisión.")
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Archivo verificado")
        .accessibilityValue("Lote de transferencia para \(transferBatch.receiver.name)")
    }
}
