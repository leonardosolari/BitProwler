import SwiftUI

struct TorrentFilesView: View {
    let torrent: QBittorrentTorrent
    @Environment(\.dismiss) var dismiss
    
    @StateObject private var viewModel: TorrentFilesViewModel
    
    @State private var isShowingErrorAlert = false
    @State private var selectedFile: TorrentFile?
    
    init(torrent: QBittorrentTorrent, container: AppContainer) {
        self.torrent = torrent
        _viewModel = StateObject(wrappedValue: TorrentFilesViewModel(
            torrent: torrent,
            qbittorrentManager: container.qbittorrentManager,
            apiService: container.qbittorrentService
        ))
    }
    
    var body: some View {
        NavigationView {
            Group {
                if viewModel.isLoading && viewModel.fileTree.isEmpty {
                    ProgressView("Loading files...")
                } else if let error = viewModel.error {
                    ContentUnavailableView("Error", systemImage: "xmark.octagon", description: Text(error))
                } else if viewModel.fileTree.isEmpty {
                    ContentUnavailableView("No Files", systemImage: "doc.questionmark", description: Text("Could not find the files for this torrent"))
                } else {
                    List(viewModel.fileTree, id: \.self, children: \.children) { node in
                        TorrentFileNodeRow(node: node, onToggle: {
                            viewModel.toggleNodeSelection(node)
                        }, onShowDetails: { file in
                            selectedFile = file
                        })
                    }
                    .accessibilityIdentifier("file_list")
                }
            }
            .navigationTitle("Torrent Files")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $selectedFile) { file in
                TorrentFileDetailsView(file: file)
            }
            .onChange(of: viewModel.error) { _, error in
                if error != nil {
                    isShowingErrorAlert = true
                }
            }
            .alert("Error", isPresented: $isShowingErrorAlert, actions: {
                Button("OK", role: .cancel) { viewModel.error = nil }
            }, message: {
                Text(viewModel.error ?? "An unknown error occurred.")
            })
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task {
                            if await viewModel.saveChanges() {
                                dismiss()
                            }
                        }
                    }
                    .disabled(viewModel.isLoading)
                    .accessibilityIdentifier("save_files_button")
                }
            }
            .task {
                await viewModel.fetchFiles()
            }
            .overlay {
                if viewModel.isLoading && !viewModel.fileTree.isEmpty {
                    ProgressView()
                        .padding()
                        .background(.thinMaterial)
                        .cornerRadius(10)
                }
            }
        }
    }
}

struct TorrentFileNodeRow: View {
    let node: TorrentFileNode
    let onToggle: () -> Void
    let onShowDetails: (TorrentFile) -> Void
    
    private var accessibilityIDComponent: String {
        if let file = node.file {
            return "file-\(file.index)"
        } else {
            return "dir-\(node.name.replacingOccurrences(of: " ", with: "-"))"
        }
    }

    var body: some View {
        HStack {
            Button(action: onToggle) {
                Image(systemName: node.isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(node.isSelected ? .accentColor : .secondary)
                    .font(.title2)
                    .frame(width: 30, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityIdentifier("file_toggle_\(accessibilityIDComponent)")
            .accessibilityValue(node.isSelected ? "Selected" : "Not Selected")
            .accessibilityLabel(node.isSelected ? "Deselect \(node.name)" : "Select \(node.name)")

            if let file = node.file {
                Button {
                    onShowDetails(file)
                } label: {
                    summary
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("file_details_\(accessibilityIDComponent)")
            } else {
                summary
            }
        }
        .padding(.vertical, 6)
        .contextMenu {
            Button(action: {
                UIPasteboard.general.string = node.name
            }) {
                Label("Copy Name", systemImage: "doc.on.doc")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("file_row_\(accessibilityIDComponent)")
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                FileIconView(filename: node.name, isDirectory: node.children != nil)
                
                Text(node.name)
                    .font(.body)
                    .lineLimit(1)
                
                Spacer()
                
                Text(Formatters.formatSize(node.totalSize))
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding(.leading, 4)
            }
            
            ProgressView(value: node.totalProgress)
                .tint(node.totalProgress >= 1.0 ? .green : .blue)
        }
    }
}

private struct TorrentFileDetailsView: View {
    let file: TorrentFile
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Name") {
                    Text((file.name as NSString).lastPathComponent)
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }

                if file.name.contains("/") {
                    Section("Path") {
                        Text(file.name)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                    }
                }

                Section {
                    LabeledContent("Size", value: Formatters.formatSize(file.size))
                    LabeledContent("Progress", value: file.progress.formatted(.percent))
                    LabeledContent("Priority") {
                        priority
                    }
                    if let availability = file.availability, availability >= 0 {
                        LabeledContent("Availability", value: availability.formatted(.percent))
                    }
                    if let isSeed = file.isSeed {
                        LabeledContent("Complete") {
                            Text(isSeed ? "Yes" : "No")
                        }
                    }
                    if let range = file.pieceRange, range.count == 2 {
                        LabeledContent("Piece range", value: "\(range[0])–\(range[1])")
                    }
                }
            }
            .navigationTitle("File Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }

    private var priority: Text {
        switch file.priority {
        case 0: Text("Do not download")
        case 1: Text("Normal")
        case 6: Text("High")
        case 7: Text("Maximum")
        default: Text(file.priority, format: .number)
        }
    }
}
