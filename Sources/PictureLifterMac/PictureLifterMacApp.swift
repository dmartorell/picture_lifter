import PictureLifterCore
import SwiftUI

@main
struct PictureLifterMacApp: App {
    var body: some Scene {
        WindowGroup("Picture Lifter") {
            MacReceiverStatusView(
                transferBatch: TransferBatch(
                    id: "example-batch",
                    receiver: MacReceiver(id: "this-mac", name: "Este Mac receptor"),
                    resources: [],
                    status: .verifiedArchive
                )
            )
        }
    }
}

private struct MacReceiverStatusView: View {
    let transferBatch: TransferBatch

    var body: some View {
        ContentUnavailableView {
            Label("Archivo verificado", systemImage: "externaldrive.badge.checkmark")
        } description: {
            Text("El Lote de transferencia se catalogará en \(transferBatch.receiver.name).")
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Archivo verificado")
        .accessibilityValue("Lote de transferencia en \(transferBatch.receiver.name)")
    }
}
