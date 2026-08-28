import Observation
import PictureLifterCore
import SwiftUI
#if os(iOS)
import VisionKit
#endif

@main
struct PictureLifterIPhoneApp: App {
    @State private var pairingManager = IPhonePairingManager()
    var body: some Scene {
        WindowGroup { IPhoneHomeView(pairingManager: pairingManager) }
    }
}

@MainActor @Observable
private final class IPhonePairingManager {
    private let book: PairingBook
    private let browser = BonjourMacBrowser()
    private var availableEndpoints: [BonjourMacEndpoint] = []
    private(set) var macs: [PairedMac] = []
    private(set) var errorMessage: String?

    init() {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!.appending(path: "PictureLifter/pairings.json")
        book = PairingBook(store: JSONFilePairingStore(fileURL: folder), secrets: KeychainPairingSecretStore())
        browser.onUpdate = { [weak self] endpoints in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.availableEndpoints = endpoints
                await self.refreshReachability()
            }
        }
    }

    func start() async { await reload(); browser.start() }
    func reload() async { macs = await book.all() }

    private func refreshReachability() async {
        await book.updateDiscovery(availableEndpoints)
        await reload()
    }

    func pair(qrPayload: String) async {
        do {
            let invitation = try PairingInvitation(qrPayload: qrPayload)
            _ = try await book.pair(invitation)
            errorMessage = nil
            await reload()
            if await browser.isAvailable(invitation) {
                _ = await book.discovered(id: invitation.macID, identity: invitation.publicIdentity, reachable: true)
                await reload()
            }
        } catch {
            errorMessage = "No se pudo emparejar este Mac receptor."
        }
    }
    func pair(shortCode: String) async {
        guard let code = ShortPairingCode(shortCode) else {
            errorMessage = "El código corto debe tener seis caracteres."
            return
        }
        guard let invitation = await browser.invitation(for: code) else {
            errorMessage = "No se encontró un Mac receptor con ese código en esta Wi-Fi."
            return
        }
        do {
            _ = try await book.pair(invitation)
            _ = await book.discovered(id: invitation.macID, identity: invitation.publicIdentity, reachable: true)
            errorMessage = nil
            await reload()
        } catch {
            errorMessage = "No se pudo emparejar este Mac receptor."
        }
    }

    func scannerUnavailable() {
        errorMessage = "El escáner QR no está disponible en este dispositivo. Usa el código corto."
    }
    func revoke(_ mac: PairedMac) async { await book.revoke(id: mac.id); await reload() }
}

private struct IPhoneHomeView: View {
    let pairingManager: IPhonePairingManager
    @State private var shortCode = ""
    @State private var isScannerPresented = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button("Escanear código QR", systemImage: "qrcode.viewfinder") {
                        #if os(iOS)
                        guard DataScannerViewController.isSupported, DataScannerViewController.isAvailable else {
                            pairingManager.scannerUnavailable()
                            return
                        }
                        isScannerPresented = true
                        #else
                        pairingManager.scannerUnavailable()
                        #endif
                    }
                } header: { Text("Código QR (recomendado)") } footer: { Text("Escanea el QR que muestra el Mac receptor para aprobar su identidad y crear una clave de transferencia.") }
                Section {
                    TextField("Código de seis caracteres", text: $shortCode)
                    Button("Usar código corto") { Task { await pairingManager.pair(shortCode: shortCode) } }.disabled(shortCode.isEmpty)
                } header: { Text("Código corto alternativo") }
                Section("Macs receptores emparejados") {
                    ForEach(pairingManager.macs) { mac in PairedMacRow(mac: mac, pairingManager: pairingManager) }
                    if pairingManager.macs.isEmpty { ContentUnavailableView("No hay Macs receptores emparejados", systemImage: "desktopcomputer") }
                }
                if let error = pairingManager.errorMessage { Text(error).foregroundStyle(.red).accessibilityLabel("Error de emparejamiento: \(error)") }
            }
            .navigationTitle("Macs receptores")
            .task { await pairingManager.start() }
            #if os(iOS)
            .sheet(isPresented: $isScannerPresented) { QRScanner { payload in isScannerPresented = false; Task { await pairingManager.pair(qrPayload: payload) } } }
            #endif
        }
    }
}

private struct PairedMacRow: View {
    let mac: PairedMac
    let pairingManager: IPhonePairingManager
    @State private var isUnpairing = false
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Label(mac.name, systemImage: mac.isReachable ? "desktopcomputer.and.arrow.down" : "desktopcomputer")
                Spacer()
                Text(mac.isReachable ? "Disponible" : "Sin conexión").foregroundStyle(.secondary)
            }
            Button(role: .destructive) { isUnpairing = true } label: {
                Label("Desemparejar", systemImage: "trash")
                    .foregroundStyle(.red)
            }
            .buttonStyle(.plain)
        }
        .swipeActions {
            Button("Desemparejar", role: .destructive) { isUnpairing = true }
        }
        .confirmationDialog("¿Desemparejar \(mac.name)?", isPresented: $isUnpairing) {
            Button("Desemparejar", role: .destructive) { Task { await pairingManager.revoke(mac) } }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Este Mac receptor dejará de estar autorizado hasta que vuelvas a emparejarlo.")
        }
    }
}

#if os(iOS)
private struct QRScanner: UIViewControllerRepresentable {
    let didScan: (String) -> Void
    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])], qualityLevel: .balanced, recognizesMultipleItems: false, isHighFrameRateTrackingEnabled: false, isGuidanceEnabled: true, isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        try? scanner.startScanning()
        return scanner
    }
    func updateUIViewController(_ uiViewController: DataScannerViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(didScan: didScan) }
    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let didScan: (String) -> Void
        init(didScan: @escaping (String) -> Void) { self.didScan = didScan }
        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            guard case let .barcode(barcode) = addedItems.first, let value = barcode.payloadStringValue else { return }
            dataScanner.stopScanning(); didScan(value)
        }
    }
}
#endif
