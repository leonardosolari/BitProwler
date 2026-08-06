import SwiftUI

struct SearchViewContainer: View {
    @EnvironmentObject private var container: AppContainer
    
    var body: some View {
        SearchView(
            prowlarrManager: container.prowlarrManager,
            searchHistoryManager: container.searchHistoryManager,
            apiService: container.prowlarrService,
            userDefaults: container.userDefaults
        )
    }
}

struct SearchView: View {
    @StateObject private var viewModel: SearchViewModel
    @EnvironmentObject private var filterViewModel: FilterViewModel
    
    @ObservedObject var prowlarrManager: GenericServerManager<ProwlarrServer>
    @ObservedObject var searchHistoryManager: SearchHistoryManager
    
    @State private var searchText = ""
    @FocusState private var isSearchFieldFocused: Bool
    
    @State private var isNavigatingToFilterManagement = false
    
    private var finalResults: [TorrentResult] {
        return filterViewModel.filterResults(viewModel.searchResults)
    }
    
    init(
        prowlarrManager: GenericServerManager<ProwlarrServer>,
        searchHistoryManager: SearchHistoryManager,
        apiService: ProwlarrAPIService,
        userDefaults: UserDefaults = .standard
    ) {
        self.prowlarrManager = prowlarrManager
        self.searchHistoryManager = searchHistoryManager
        _viewModel = StateObject(wrappedValue: SearchViewModel(
            apiService: apiService,
            prowlarrManager: prowlarrManager,
            searchHistoryManager: searchHistoryManager,
            userDefaults: userDefaults
        ))
    }
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                searchAndFilterBar
                mainContent
            }
            .navigationDestination(isPresented: $isNavigatingToFilterManagement) {
                FilterManagementView()
            }
            .navigationTitle("Search Torrents")
            .alert("Error", isPresented: $viewModel.showError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(viewModel.errorMessage ?? "Si è verificato un errore durante la ricerca")
            }
            .overlay {
                if viewModel.isLoading {
                    ProgressView("Searching...")
                        .padding()
                        .background(.thinMaterial)
                        .cornerRadius(10)
                        .shadow(radius: 10)
                        .accessibilityIdentifier("loading_indicator")
                }
            }
            .task(id: prowlarrManager.activeServerId) {
                await viewModel.loadAvailableSearchIndexers()
            }
        }
    }
        
    @ViewBuilder
    private var mainContent: some View {
        if prowlarrManager.activeServer == nil {
            ContentUnavailableView {
                Label("Configuration Required", systemImage: "gear")
            } description: {
                Text("Go to settings to configure a Prowlarr server")
            }
            .accessibilityIdentifier("search_empty_state_no_server")
        } else if viewModel.showError {
            ContentUnavailableView {
                Label("Search Error", systemImage: "exclamationmark.triangle")
            } description: {
                Text(viewModel.errorMessage ?? "Si è verificato un errore sconosciuto.")
            } actions: {
                Button("Try Again") { executeSearch() }.buttonStyle(.borderedProminent)
            }
            .accessibilityIdentifier("search_error_view")
        } else if !viewModel.hasSearched && !searchHistoryManager.searches.isEmpty {
            List {
                Section {
                    ForEach(searchHistoryManager.searches, id: \.self) { term in
                        Button(action: {
                            searchText = term
                            executeSearch()
                        }) {
                            HStack {
                                Image(systemName: "magnifyingglass")
                                Text(term)
                                Spacer()
                            }
                        }
                        .foregroundColor(.primary)
                        .accessibilityIdentifier("history_item_\(term)")
                    }
                } header: {
                    HStack {
                        Text("Recent Searches")
                        Spacer()
                        Button("Clear") {
                            searchHistoryManager.clearHistory()
                        }
                        .font(.caption)
                        .accessibilityIdentifier("clear_history_button")
                    }
                }
            }
            .accessibilityIdentifier("search_history_list")
        } else if finalResults.isEmpty && viewModel.hasSearched {
            ContentUnavailableView(
                "No Results",
                systemImage: "magnifyingglass",
                description: Text(noResultsDescription)
            )
            .accessibilityIdentifier(viewModel.searchResults.isEmpty ? "search_empty_state_no_results" : "search_empty_state_filtered_out")
        } else if !viewModel.hasSearched {
            ContentUnavailableView(
                "Search Torrents",
                systemImage: "magnifyingglass",
                description: Text("Enter a term and press Search")
            )
        } else {
            List(Array(finalResults.enumerated()), id: \.offset) { item in
                TorrentResultRow(result: item.element)
            }
            .listStyle(.plain)
            .accessibilityIdentifier("search_results_list")
        }
    }
    
    private func executeSearch() {
        guard !searchText.isEmpty else { return }
        Task {
            await viewModel.search(query: searchText)
        }
    }
    
    private var noResultsDescription: String {
        if !viewModel.availableSearchIndexers.isEmpty && viewModel.selectedSearchIndexerIDs.isEmpty {
            return "No search indexers selected"
        }
        
        return viewModel.searchResults.isEmpty ?
            "No torrents found for '\(searchText)'" :
            "No results match the active filters"
    }
}


private struct FilterMenuWrapper: View {
    @EnvironmentObject var filterViewModel: FilterViewModel
    @Binding var isNavigating: Bool

    var body: some View {
        Menu {
            if filterViewModel.filters.isEmpty {
                Label("No filter configured", systemImage: "xmark.circle")
                    .disabled(true)
            } else {
                Section("Quick Filters") {
                    ForEach(filterViewModel.filters) { filter in
                        Toggle(isOn: Binding(
                            get: { filter.isEnabled },
                            set: { _ in filterViewModel.toggleFilter(filter) }
                        )) {
                            Text(filter.name)
                        }
                    }
                }
            }
            
            Divider()
            
            Button(action: { isNavigating = true }) {
                Label("Manage Filters", systemImage: "slider.horizontal.3")
            }
            
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "line.3.horizontal.decrease.circle")
                Text("Filters")
                let activeFilterCount = filterViewModel.filters.filter({ $0.isEnabled }).count
                if activeFilterCount > 0 {
                    Text("(\(activeFilterCount))")
                        .fontWeight(.bold)
                }
            }
            .font(.subheadline)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.accentColor.opacity(0.1))
            .cornerRadius(8)
            .foregroundColor(.accentColor)
        }
        .accessibilityIdentifier("filters_menu_button")
    }
}

private struct IndexerFilterMenu: View {
    @ObservedObject var viewModel: SearchViewModel
    
    var body: some View {
        Menu {
            Button("Select All") {
                viewModel.selectedIndexerIDs = Set(viewModel.allIndexers)
            }
            .accessibilityIdentifier("indexer_filter_select_all")
            Button("Deselect All") {
                viewModel.selectedIndexerIDs.removeAll()
            }
            .accessibilityIdentifier("indexer_filter_deselect_all")
            
            Divider()
            
            ForEach(viewModel.allIndexers, id: \.self) { indexer in
                Button(action: {
                    if viewModel.selectedIndexerIDs.contains(indexer) {
                        viewModel.selectedIndexerIDs.remove(indexer)
                    } else {
                        viewModel.selectedIndexerIDs.insert(indexer)
                    }
                }) {
                    HStack {
                        if viewModel.selectedIndexerIDs.contains(indexer) {
                            Image(systemName: "checkmark")
                        }
                        Text(indexer)
                    }
                }
                .accessibilityIdentifier("indexer_filter_option_\(indexer)")
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "square.stack.3d.up")
                Text("Indexer")
                if !viewModel.selectedIndexerIDs.isEmpty {
                    Text("(\(viewModel.selectedIndexerIDs.count))")
                        .fontWeight(.bold)
                }
            }
            .font(.subheadline)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.accentColor.opacity(0.1))
            .cornerRadius(8)
            .foregroundColor(.accentColor)
        }
        .accessibilityIdentifier("indexer_filter_menu_button")
    }
}

private struct SearchIndexerSelectionSection: View {
    @ObservedObject var viewModel: SearchViewModel
    @State private var isExpanded = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: 10) {
                    Label("Search Indexers", systemImage: "server.rack")
                        .font(.subheadline.weight(.semibold))
                    
                    Spacer()
                    
                    headerStatus
                    
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(Text("Search Indexers"))
            .accessibilityValue(Text(accessibilityStatusText))
            .accessibilityHint(Text(isExpanded ? "Hide indexer choices" : "Show indexer choices"))
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("search_indexer_header_button")
            
            if isExpanded {
                expandedContent
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal)
        .padding(.top, 10)
        .padding(.bottom, isExpanded ? 12 : 10)
        .accessibilityIdentifier("search_indexer_section")
    }
    
    private var accessibilityStatusText: String {
        if viewModel.isLoadingIndexers {
            return "Loading"
        } else if viewModel.indexerLoadError != nil {
            return "Unable to load indexers"
        } else if !viewModel.availableSearchIndexers.isEmpty {
            return "\(viewModel.selectedSearchIndexerCount) of \(viewModel.availableSearchIndexers.count) active"
        } else {
            return "No search indexers"
        }
    }
    
    @ViewBuilder
    private var headerStatus: some View {
        if viewModel.isLoadingIndexers {
            ProgressView()
                .controlSize(.small)
                .accessibilityIdentifier("search_indexer_loading")
        } else if viewModel.indexerLoadError != nil {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.caption)
                .foregroundColor(.orange)
                .accessibilityIdentifier("search_indexer_error_indicator")
        } else if !viewModel.availableSearchIndexers.isEmpty {
            Text("\(viewModel.selectedSearchIndexerCount) of \(viewModel.availableSearchIndexers.count) active")
                .font(.caption)
                .foregroundColor(.secondary)
                .accessibilityIdentifier("search_indexer_summary")
        }
    }
    
    @ViewBuilder
    private var expandedContent: some View {
        if let indexerLoadError = viewModel.indexerLoadError {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundColor(.orange)
                Text(indexerLoadError)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                Spacer()
                Button {
                    Task {
                        await viewModel.loadAvailableSearchIndexers()
                    }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .help("Reload")
                .accessibilityLabel("Reload search indexers")
                .accessibilityIdentifier("search_indexer_reload_button")
            }
        } else if viewModel.availableSearchIndexers.isEmpty {
            Text(viewModel.isLoadingIndexers ? "Loading indexers..." : "No search indexers available")
                .font(.caption)
                .foregroundColor(.secondary)
                .accessibilityIdentifier("search_indexer_empty_state")
        } else {
            HStack(spacing: 8) {
                Button(action: viewModel.selectAllSearchIndexers) {
                    Label("All", systemImage: "checkmark.circle")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
                .disabled(viewModel.selectedSearchIndexerCount == viewModel.availableSearchIndexers.count)
                .help("Select all")
                .accessibilityLabel("Select all search indexers")
                .accessibilityIdentifier("search_indexer_select_all_button")
                
                Button(action: viewModel.deselectAllSearchIndexers) {
                    Label("None", systemImage: "xmark.circle")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
                .disabled(viewModel.selectedSearchIndexerIDs.isEmpty)
                .help("Deselect all")
                .accessibilityLabel("Deselect all search indexers")
                .accessibilityIdentifier("search_indexer_deselect_all_button")
                
                Spacer()
            }
            
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(viewModel.availableSearchIndexers) { indexer in
                        SearchIndexerChip(indexer: indexer, isSelected: viewModel.selectedSearchIndexerIDs.contains(indexer.id)) {
                            viewModel.toggleSearchIndexer(indexer)
                        }
                    }
                }
                .padding(.vertical, 1)
            }
        }
    }
}

private struct SearchIndexerChip: View {
    let indexer: ProwlarrIndexer
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.caption.weight(.semibold))
                Text(indexer.name)
                    .font(.caption)
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .foregroundColor(isSelected ? .accentColor : .secondary)
            .background(isSelected ? Color.accentColor.opacity(0.14) : Color(UIColor.secondarySystemGroupedBackground))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(isSelected ? Color.accentColor.opacity(0.35) : Color.secondary.opacity(0.18), lineWidth: 1)
            )
            .cornerRadius(8)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(indexer.name) \(isSelected ? "active" : "inactive")")
        .accessibilityIdentifier("search_indexer_toggle_\(indexer.name)")
    }
}

extension SearchView {
    var searchAndFilterBar: some View {
        VStack(spacing: 0) {
            HStack {
                TextField("Search...", text: $searchText)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                    .focused($isSearchFieldFocused)
                    .onSubmit(executeSearch)
                    .submitLabel(.search)
                    .accessibilityIdentifier("search_field")
                
                Button(action: {
                    isSearchFieldFocused = false
                    executeSearch()
                }) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.white)
                        .padding(8)
                        .background(Color.accentColor)
                        .cornerRadius(8)
                }
                .disabled(searchText.isEmpty)
                .accessibilityIdentifier("search_button")
            }
            .padding(.horizontal)
            .padding(.top)
            
            if prowlarrManager.activeServer != nil {
                SearchIndexerSelectionSection(viewModel: viewModel)
            }
            
            if !viewModel.searchResults.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        FilterMenuWrapper(isNavigating: $isNavigatingToFilterManagement)
                        
                        if !viewModel.allIndexers.isEmpty {
                            IndexerFilterMenu(viewModel: viewModel)
                        }
                        
                        Spacer()
                        SearchResultSortMenu(viewModel: viewModel)
                    }
                    .padding(.horizontal)
                }
                .padding(.vertical, 8)
            }
        }
        .background(Color.systemGroupedBackground)
    }
}

#Preview {
    ContentView()
}
