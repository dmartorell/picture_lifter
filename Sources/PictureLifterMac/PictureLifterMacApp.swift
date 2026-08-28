import AppKit
import CoreImage
import Observation
import PictureLifterCore
import Security
import SwiftUI
import UniformTypeIdentifiers

@main
struct PictureLifterMacApp: App {
    @State private var receptionFolder = ReceptionFolderSelection()
    @State private var pairing = MacPairingSession()

    var body: some Scene {
        WindowGroup("Picture Lifter") {
            MacReceiverHomeView(receptionFolder: receptionFolder, pairing: pairing)
        }
        Settings { ReceptionFolderSettingsView(receptionFolder: receptionFolder) }
    }
}

@MainActor @Observable
private final class MacPairingSession {
    private static let macIDKey = "receiverID"
    private static let identityKey = "receiverIdentity"
    private static let secretService = "com.picturelifter.receiver-pairing"
    private let advertiser = BonjourMacAdvertiser()
    private let macID: String
    private let macName: String
    private let publicIdentity: String
    private var pairingExpiration: Task<Void, Never>?
    private(set) var invitation: PairingInvitation?

    init(defaults: UserDefaults = .standard) {
        macID = defaults.string(forKey: Self.macIDKey) ?? UUID().uuidString
        publicIdentity = defaults.string(forKey: Self.identityKey) ?? UUID().uuidString
        macName = Host.current().localizedName ?? "Mac receptor"
        defaults.set(macID, forKey: Self.macIDKey)
        defaults.set(publicIdentity, forKey: Self.identityKey)
    }

    func advertise(isConfigured: Bool) {
        guard isConfigured else { advertiser.stop(); return }
        try? advertiser.start(macID: macID, macName: macName, publicIdentity: publicIdentity)
    }

    func beginPairing() {
        cancelPairing()
        var secret = Data(count: 32)
        guard secret.withUnsafeMutableBytes({ SecRandomCopyBytes(kSecRandomDefault, 32, $0.baseAddress!) }) == errSecSuccess else { return }
        let invitation = PairingInvitation(macID: macID, macName: macName, publicIdentity: publicIdentity, sharedSecret: secret)
        self.invitation = invitation
        advertiser.beginPairing(invitation: invitation) { [weak self] in
            Task { @MainActor [weak self] in self?.completePairing(invitation) }
        }
        pairingExpiration = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(300))
            guard !Task.isCancelled else { return }
            self?.cancelPairing()
        }
    }

    func cancelPairing() {
        pairingExpiration?.cancel()
        pairingExpiration = nil
        invitation = nil
        advertiser.endPairing()
    }

    private func completePairing(_ invitation: PairingInvitation) {
        pairingExpiration?.cancel()
        pairingExpiration = nil
        save(secret: invitation.sharedSecret)
        self.invitation = nil
    }

    private func save(secret: Data) {
        let query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: Self.secretService, kSecAttrAccount: macID]
        let attributes: [CFString: Any] = [kSecValueData: secret, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlock]
        if SecItemUpdate(query as CFDictionary, attributes as CFDictionary) == errSecItemNotFound {
            var item = query
            attributes.forEach { item[$0.key] = $0.value }
            SecItemAdd(item as CFDictionary, nil)
        }
    }
}

private struct MacReceiverHomeView: View {
    let receptionFolder: ReceptionFolderSelection
    let pairing: MacPairingSession
    @State private var isFolderImporterPresented = false

    var body: some View {
        VStack(spacing: 16) {
            ReceptionFolderSummary(receptionFolder: receptionFolder, showImporter: $isFolderImporterPresented)
            if receptionFolder.folderURL != nil { MacPairingView(pairing: pairing) }
            if let accessError = receptionFolder.accessError {
                Text(accessError).foregroundStyle(.red).accessibilityLabel("Error de Carpeta de recepción: \(accessError)")
            }
        }
        .padding()
        .task(id: receptionFolder.folderURL) { pairing.advertise(isConfigured: receptionFolder.folderURL != nil) }
        .fileImporter(isPresented: $isFolderImporterPresented, allowedContentTypes: [.folder], allowsMultipleSelection: false) { result in
            if case let .success(urls) = result, let folder = urls.first { receptionFolder.select(folder) }
        }
        .fileDialogMessage("Elige dónde guardar los recursos multimedia recibidos.")
        .fileDialogConfirmationLabel("Usar carpeta")
    }
}

private struct ReceptionFolderSummary: View {
    let receptionFolder: ReceptionFolderSelection
    @Binding var showImporter: Bool
    var body: some View {
        if let folder = receptionFolder.folderURL {
            ContentUnavailableView {
                Label("Mac receptor configurado", systemImage: "externaldrive.badge.checkmark")
            } description: {
                Text("Los Lotes de transferencia posteriores se guardarán directamente en \(folder.path).")
            } actions: {
                Button("Cambiar Carpeta de recepción") { showImporter = true }
            }
        } else {
            ContentUnavailableView {
                Label("Elige una Carpeta de recepción", systemImage: "folder.badge.plus")
            } description: {
                Text("Los recursos multimedia recibidos se organizarán por año y mes y se registrarán en el Catálogo de archivo.")
            } actions: {
                Button("Elegir Carpeta de recepción") { showImporter = true }
            }
        }
    }
}

private struct MacPairingView: View {
    let pairing: MacPairingSession
    private let context = CIContext()

    var body: some View {
        VStack(spacing: 8) {
            if let invitation = pairing.invitation {
                Text("Emparejar iPhone").font(.headline)
                Text("Escanea este código QR desde el iPhone.").font(.subheadline)
                if let image = qrImage(for: invitation) {
                    Image(nsImage: image).interpolation(.none).resizable().scaledToFit().frame(width: 180, height: 180).accessibilityLabel("Código QR para emparejar este Mac receptor")
                }
                Text("¿No puedes escanearlo? Código corto: \(invitation.shortCode.description)").font(.footnote).textSelection(.enabled)
                Button("Cancelar") { pairing.cancelPairing() }
            } else {
                Button("Emparejar un iPhone", systemImage: "iphone.and.arrow.forward") { pairing.beginPairing() }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Emparejamiento de Mac receptor")
    }

    private func qrImage(for invitation: PairingInvitation) -> NSImage? {
        guard let payload = try? invitation.qrPayload(), let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(Data(payload.utf8), forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let output = filter.outputImage, let cgImage = context.createCGImage(output.transformed(by: CGAffineTransform(scaleX: 8, y: 8)), from: output.extent.applying(CGAffineTransform(scaleX: 8, y: 8))) else { return nil }
        return NSImage(cgImage: cgImage, size: NSSize(width: 180, height: 180))
    }
}

/// Holds the security scope for the selected Carpeta de recepción for the lifetime of the app.
@MainActor @Observable
private final class ReceptionFolderSelection {
    private static let bookmarkKey = "receptionFolderBookmark"
    private let defaults: UserDefaults
    private var securityScopedFolder: URL?
    private(set) var folderURL: URL?
    private(set) var accessError: String?
    init(defaults: UserDefaults = .standard) { self.defaults = defaults; restore() }
    func select(_ folder: URL) {
        guard folder.startAccessingSecurityScopedResource() else { accessError = "No se pudo acceder a la Carpeta de recepción seleccionada."; return }
        do {
            let bookmark = try folder.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
            securityScopedFolder?.stopAccessingSecurityScopedResource(); securityScopedFolder = folder; defaults.set(bookmark, forKey: Self.bookmarkKey); folderURL = folder; accessError = nil
        } catch { folder.stopAccessingSecurityScopedResource(); accessError = "No se pudo guardar la Carpeta de recepción: \(error.localizedDescription)" }
    }
    func makeReceptionStore() -> MacReceptionStore? { folderURL.map { MacReceptionStore(root: $0) } }
    private func restore() {
        guard let bookmark = defaults.data(forKey: Self.bookmarkKey) else { return }; var isStale = false
        do {
            let folder = try URL(resolvingBookmarkData: bookmark, options: [.withSecurityScope, .withoutUI], relativeTo: nil, bookmarkDataIsStale: &isStale)
            guard folder.startAccessingSecurityScopedResource() else { accessError = "La última Carpeta de recepción ya no está accesible."; return }
            securityScopedFolder = folder; folderURL = folder
            if isStale { defaults.set(try folder.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil), forKey: Self.bookmarkKey) }
        } catch { accessError = "No se pudo recuperar la última Carpeta de recepción." }
    }
}

private struct ReceptionFolderSettingsView: View {
    let receptionFolder: ReceptionFolderSelection
    @State private var isFolderImporterPresented = false
    var body: some View {
        Form {
            Section {
                if let folder = receptionFolder.folderURL { Text(folder.path).textSelection(.enabled) } else { Text("Sin configurar").foregroundStyle(.secondary) }
                Button("Cambiar Carpeta de recepción") { isFolderImporterPresented = true }
            } header: { Text("Carpeta de recepción") } footer: { Text("Los Lotes de transferencia posteriores se guardan sin confirmación adicional en esta carpeta.") }
        }.padding().frame(width: 440)
        .fileImporter(isPresented: $isFolderImporterPresented, allowedContentTypes: [.folder], allowsMultipleSelection: false) { result in if case let .success(urls) = result, let folder = urls.first { receptionFolder.select(folder) } }
        .fileDialogMessage("Elige dónde guardar los recursos multimedia recibidos.").fileDialogConfirmationLabel("Usar carpeta")
    }
}
