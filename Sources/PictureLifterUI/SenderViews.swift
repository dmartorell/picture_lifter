import Observation
import PictureLifterCore
import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Inject PhotoKit and transport adapters from the iPhone app composition root.
@Observable @MainActor public final class SenderViewModel {
    public private(set) var resources: [MediaResource]
    public private(set) var selectedIDs: Set<String> = []
    public var receipt: ArchiveReceipt?
    public var selectedResource: MediaResource?
    public private(set) var cleanupExclusions: Set<String> = []
    public private(set) var deletionResult: DeletionResult?
    public private(set) var requiresSingleMacWarning = false
    /// This acknowledgement is intentionally in-memory: it is required again after reinstalling.
    public var hasAcceptedSingleMacWarning = false
    public init(resources: [MediaResource] = []) { self.resources = resources.sorted { ($0.captureDate ?? .distantPast) > ($1.captureDate ?? .distantPast) } }
    public func replaceFototeca(with resources: [MediaResource]) { self.resources = resources.sorted { ($0.captureDate ?? .distantPast) > ($1.captureDate ?? .distantPast) } }
    public func toggle(_ resource: MediaResource) { if !selectedIDs.insert(resource.id).inserted { selectedIDs.remove(resource.id) } }
    public func select(_ candidates: [MediaResource]) { selectedIDs.formUnion(candidates.map(\.id)) }
    public var selection: [MediaResource] { resources.filter { selectedIDs.contains($0.id) } }
    public func suggestedLots(grouping: SuggestedLotGrouping, now: Date = .now) -> [SuggestedLot] {
        CandidateRanking().suggestedLots(from: resources, grouping: grouping, now: now)
    }
    public func toggleCleanupExclusion(_ resourceID: String) {
        if !cleanupExclusions.insert(resourceID).inserted { cleanupExclusions.remove(resourceID) }
    }
    public func cleanupProposal(with coordinator: ArchiveCoordinator) async -> CleanupProposal? {
        guard let receipt else { return nil }
        return await coordinator.cleanupProposal(for: receipt, excluding: cleanupExclusions)
    }
    /// Deletion is always a separate user action. The first attempt stops at the single-Mac warning;
    /// the app composition root presents the native deletion confirmation only after acceptance.
    public func delete(_ proposal: CleanupProposal, with coordinator: ArchiveCoordinator) async {
        guard hasAcceptedSingleMacWarning else {
            requiresSingleMacWarning = true
            return
        }
        requiresSingleMacWarning = false
        deletionResult = await coordinator.delete(proposal)
    }
    public func archive(_ lot: TransferLot, with coordinator: ArchiveCoordinator, iCloudApproval: @escaping @Sendable (Int, Int64) async -> Bool) async throws {
        receipt = try await coordinator.archive(lot: lot, approved: true, confirmICloudDownload: iCloudApproval)
    }
}

public struct FototecaInicialView: View {
    @Bindable private var model: SenderViewModel
    @State private var columnCount = 3
    public init(model: SenderViewModel) { self.model = model }
    public var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: columnCount), spacing: 2) {
                    ForEach(model.resources) { resource in
                        Button { model.selectedResource = resource } label: {
                            ResourceTile(resource: resource, selected: model.selectedIDs.contains(resource.id))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(resource.originalName)
                        .accessibilityValue(model.selectedIDs.contains(resource.id) ? "Seleccionado" : "No seleccionado")
                        .contextMenu { Button(model.selectedIDs.contains(resource.id) ? "Deseleccionar" : "Seleccionar") { model.toggle(resource) } }
                    }
                }
            }
            .navigationTitle("Fototeca")
            .toolbar {
                ToolbarItem { Stepper("Zoom", value: $columnCount, in: 2...6).labelsHidden() }
                ToolbarItem { Text("\(model.selection.count) seleccionados") }
            }
            .sheet(item: $model.selectedResource) { resource in
                ResourceDetailView(resource: resource, isSelected: model.selectedIDs.contains(resource.id)) { model.toggle(resource) }
            }
            .sheet(item: $model.receipt) { receipt in ArchiveReceiptView(receipt: receipt) }
        }
    }
}

private struct ResourceTile: View {
    let resource: MediaResource; let selected: Bool
    var body: some View {
        ZStack(alignment: .topTrailing) {
            ReceiptThumbnail(resource: resource).aspectRatio(1, contentMode: .fit)
                .overlay { Image(systemName: resource.mediaType == .video ? "video" : "photo").font(.title).foregroundStyle(.secondary) }
            if selected { Image(systemName: "checkmark.circle.fill").foregroundStyle(.white, .blue).padding(5) }
        }.clipShape(.rect(cornerRadius: 4))
    }
}

private struct ResourceDetailView: View {
    let resource: MediaResource; let isSelected: Bool; let toggle: () -> Void
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: resource.mediaType == .video ? "video.fill" : "photo.fill").font(.system(size: 90))
            Text(resource.originalName).font(.headline)
            Text(ByteCountFormatter.string(fromByteCount: resource.byteCount, countStyle: .file))
            Button(isSelected ? "Deseleccionar" : "Seleccionar", action: toggle).buttonStyle(.borderedProminent)
        }.padding().accessibilityElement(children: .contain)
    }
}

public struct ArchiveReceiptView: View {
    public let receipt: ArchiveReceipt
    public init(receipt: ArchiveReceipt) { self.receipt = receipt }
    public var body: some View {
        List(receipt.resources) { item in
            HStack {
                ReceiptThumbnail(resource: item.resource).frame(width: 52, height: 52)
                Label(item.resource.originalName, systemImage: item.state == .sent || item.state == .omitted ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(item.state == .sent || item.state == .omitted ? .green : .orange)
            }
        }.navigationTitle("Recibo visual de archivo")
    }
}

public struct CandidateReviewView: View {
    public let lots: [SuggestedLot]
    public let select: ([MediaResource]) -> Void
    public init(lots: [SuggestedLot], select: @escaping ([MediaResource]) -> Void) { self.lots = lots; self.select = select }
    public var body: some View {
        List(lots) { lot in
            Button { select(lot.resources) } label: {
                VStack(alignment: .leading) {
                    Text(lot.label)
                    Text("\(lot.resources.count) recursos · \(ByteCountFormatter.string(fromByteCount: lot.totalByteCount, countStyle: .file))").font(.caption).foregroundStyle(.secondary)
                }
            }
            .accessibilityLabel("Lote sugerido \(lot.label)")
        }.navigationTitle("Candidatos a liberar")
    }
}

public struct CleanupReviewView: View {
    public let proposal: CleanupProposal
    public let excludedIDs: Set<String>
    public let toggleExclusion: (String) -> Void
    public init(proposal: CleanupProposal, excludedIDs: Set<String>, toggleExclusion: @escaping (String) -> Void) { self.proposal = proposal; self.excludedIDs = excludedIDs; self.toggleExclusion = toggleExclusion }
    public var body: some View {
        List {
            Section {
                Text(CleanupProposal.recentlyDeletedExplanation)
                Text("Una única copia en el Mac no equivale a una copia de seguridad externa.").foregroundStyle(.orange)
            }
            Section {
                ForEach(proposal.resources) { item in
                    Button { toggleExclusion(item.id) } label: {
                        Label(item.resource.originalName, systemImage: excludedIDs.contains(item.id) ? "circle" : "checkmark.circle.fill")
                    }
                }
            }
        }.navigationTitle("Limpieza propuesta")
    }
}

private struct ReceiptThumbnail: View {
    let resource: MediaResource
    var body: some View {
        Group {
            #if canImport(UIKit)
            if let data = resource.thumbnail, let image = UIImage(data: data) { Image(uiImage: image).resizable().scaledToFill() }
            else { Rectangle().fill(.tertiary) }
            #elseif canImport(AppKit)
            if let data = resource.thumbnail, let image = NSImage(data: data) { Image(nsImage: image).resizable().scaledToFill() }
            else { Rectangle().fill(.tertiary) }
            #else
            Rectangle().fill(.tertiary)
            #endif
        }.clipped().clipShape(.rect(cornerRadius: 4))
    }
}
