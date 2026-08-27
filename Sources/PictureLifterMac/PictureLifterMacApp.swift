import Observation
import PictureLifterCore
import SwiftUI
import UniformTypeIdentifiers

@main
struct PictureLifterMacApp: App {
    @State private var receptionFolder = ReceptionFolderSelection()

    var body: some Scene {
        WindowGroup("Picture Lifter") {
            MacReceiverHomeView(receptionFolder: receptionFolder)
        }

        Settings {
            ReceptionFolderSettingsView(receptionFolder: receptionFolder)
        }
    }
}

/// Holds the security scope for the selected Carpeta de recepción for the lifetime of the app.
@MainActor
@Observable
private final class ReceptionFolderSelection {
    private static let bookmarkKey = "receptionFolderBookmark"

    private let defaults: UserDefaults
    private var securityScopedFolder: URL?

    private(set) var folderURL: URL?
    private(set) var accessError: String?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        restore()
    }

    func select(_ folder: URL) {
        guard folder.startAccessingSecurityScopedResource() else {
            accessError = "No se pudo acceder a la Carpeta de recepción seleccionada."
            return
        }
        do {
            let bookmark = try folder.bookmarkData(
                options: .withSecurityScope,
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
            securityScopedFolder?.stopAccessingSecurityScopedResource()
            securityScopedFolder = folder
            defaults.set(bookmark, forKey: Self.bookmarkKey)
            folderURL = folder
            accessError = nil
        } catch {
            folder.stopAccessingSecurityScopedResource()
            accessError = "No se pudo guardar la Carpeta de recepción: \(error.localizedDescription)"
        }
    }

    func makeReceptionStore() -> MacReceptionStore? {
        folderURL.map { MacReceptionStore(root: $0) }
    }

    private func restore() {
        guard let bookmark = defaults.data(forKey: Self.bookmarkKey) else { return }
        var isStale = false
        do {
            let folder = try URL(
                resolvingBookmarkData: bookmark,
                options: [.withSecurityScope, .withoutUI],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            )
            guard folder.startAccessingSecurityScopedResource() else {
                accessError = "La última Carpeta de recepción ya no está accesible."
                return
            }
            securityScopedFolder = folder
            folderURL = folder
            if isStale {
                defaults.set(
                    try folder.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil),
                    forKey: Self.bookmarkKey
                )
            }
        } catch {
            accessError = "No se pudo recuperar la última Carpeta de recepción."
        }
    }
}

private struct MacReceiverHomeView: View {
    let receptionFolder: ReceptionFolderSelection
    @State private var isFolderImporterPresented = false

    var body: some View {
        VStack(spacing: 16) {
            if let folder = receptionFolder.folderURL {
                ContentUnavailableView {
                    Label("Mac receptor configurado", systemImage: "externaldrive.badge.checkmark")
                } description: {
                    Text("Los Lotes de transferencia posteriores se guardarán directamente en \(folder.path).")
                } actions: {
                    Button("Cambiar Carpeta de recepción") {
                        isFolderImporterPresented = true
                    }
                    SettingsLink {
                        Label("Configuración", systemImage: "gear")
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Mac receptor configurado")
                .accessibilityValue("Carpeta de recepción: \(folder.path)")
            } else {
                ContentUnavailableView {
                    Label("Elige una Carpeta de recepción", systemImage: "folder.badge.plus")
                } description: {
                    Text("Los recursos multimedia recibidos se organizarán por año y mes y se registrarán en el Catálogo de archivo.")
                } actions: {
                    Button("Elegir Carpeta de recepción") {
                        isFolderImporterPresented = true
                    }
                    SettingsLink {
                        Label("Configuración", systemImage: "gear")
                    }
                }
            }

            if let accessError = receptionFolder.accessError {
                Text(accessError)
                    .foregroundStyle(.red)
                    .accessibilityLabel("Error de Carpeta de recepción: \(accessError)")
            }
        }
        .padding()
        .fileImporter(
            isPresented: $isFolderImporterPresented,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            if case let .success(urls) = result, let folder = urls.first {
                receptionFolder.select(folder)
            }
        }
        .fileDialogMessage("Elige dónde guardar los recursos multimedia recibidos.")
        .fileDialogConfirmationLabel("Usar carpeta")
    }
}

private struct ReceptionFolderSettingsView: View {
    let receptionFolder: ReceptionFolderSelection
    @State private var isFolderImporterPresented = false

    var body: some View {
        Form {
            Section {
                if let folder = receptionFolder.folderURL {
                    Text(folder.path)
                        .textSelection(.enabled)
                } else {
                    Text("Sin configurar")
                        .foregroundStyle(.secondary)
                }
                Button("Cambiar Carpeta de recepción") {
                    isFolderImporterPresented = true
                }
            } header: {
                Text("Carpeta de recepción")
            } footer: {
                Text("Los Lotes de transferencia posteriores se guardan sin confirmación adicional en esta carpeta.")
            }
        }
        .padding()
        .frame(width: 440)
        .fileImporter(
            isPresented: $isFolderImporterPresented,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            if case let .success(urls) = result, let folder = urls.first {
                receptionFolder.select(folder)
            }
        }
        .fileDialogMessage("Elige dónde guardar los recursos multimedia recibidos.")
        .fileDialogConfirmationLabel("Usar carpeta")
    }
}
