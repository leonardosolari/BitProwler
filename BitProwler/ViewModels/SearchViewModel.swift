import Foundation
import Combine

@MainActor
class SearchViewModel: ObservableObject {
    @Published var searchResults: [TorrentResult] = []
    @Published var isLoading = false
    @Published var showError = false
    @Published var errorMessage: String?
    @Published var hasSearched = false
    
    @Published var activeSortDescriptor: SortDescriptor<SortOption> {
        didSet {
            applyFiltersAndSorting()
            saveSortDescriptor()
        }
    }
    
    @Published var allIndexers: [String] = []
    @Published var selectedIndexerIDs: Set<String> = [] {
        didSet {
            applyFiltersAndSorting()
        }
    }
    @Published var availableSearchIndexers: [ProwlarrIndexer] = []
    @Published var selectedSearchIndexerIDs: Set<Int> = [] {
        didSet {
            guard shouldPersistSearchIndexerSelection else { return }
            saveSearchIndexerSelection()
        }
    }
    @Published var isLoadingIndexers = false
    @Published var indexerLoadError: String?
    
    private let apiService: ProwlarrAPIService
    private let prowlarrManager: GenericServerManager<ProwlarrServer>
    let searchHistoryManager: SearchHistoryManager
    
    private var originalResults: [TorrentResult] = []
    private let userDefaults: UserDefaults
    private let sortDescriptorKey = "searchViewSortDescriptor"
    private let selectedSearchIndexerIDsKeyPrefix = "searchViewSelectedSearchIndexerIDs"
    private var loadedSearchIndexerServerID: UUID?
    private var shouldPersistSearchIndexerSelection = true
    
    init(
        apiService: ProwlarrAPIService,
        prowlarrManager: GenericServerManager<ProwlarrServer>,
        searchHistoryManager: SearchHistoryManager,
        userDefaults: UserDefaults = .standard
    ) {
        self.apiService = apiService
        self.prowlarrManager = prowlarrManager
        self.searchHistoryManager = searchHistoryManager
        self.userDefaults = userDefaults
        
        if let data = userDefaults.data(forKey: sortDescriptorKey),
           let decodedDescriptor = try? JSONDecoder().decode(SortDescriptor<SortOption>.self, from: data) {
            self.activeSortDescriptor = decodedDescriptor
        } else {
            self.activeSortDescriptor = SortDescriptor(option: .seeders, direction: .descending)
        }
    }
    
    var selectedSearchIndexerCount: Int {
        selectedSearchIndexerIDs.intersection(availableSearchIndexers.map(\.id)).count
    }
    
    func loadAvailableSearchIndexers() async {
        guard let prowlarrServer = prowlarrManager.activeServer else {
            availableSearchIndexers = []
            updateSelectedSearchIndexerIDs([], persist: false)
            loadedSearchIndexerServerID = nil
            indexerLoadError = nil
            isLoadingIndexers = false
            return
        }
        
        isLoadingIndexers = true
        indexerLoadError = nil
        
        do {
            let indexers = try await apiService.fetchIndexers(on: prowlarrServer)
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            
            guard prowlarrManager.activeServer?.id == prowlarrServer.id else {
                isLoadingIndexers = false
                return
            }
            
            availableSearchIndexers = indexers
            loadedSearchIndexerServerID = prowlarrServer.id
            updateSelectedSearchIndexerIDs(
                restoredSearchIndexerSelection(for: prowlarrServer, availableIndexers: indexers),
                persist: hasSavedSearchIndexerSelection(for: prowlarrServer.id)
            )
            isLoadingIndexers = false
        } catch {
            guard prowlarrManager.activeServer?.id == prowlarrServer.id else {
                isLoadingIndexers = false
                return
            }
            
            availableSearchIndexers = []
            loadedSearchIndexerServerID = prowlarrServer.id
            indexerLoadError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            isLoadingIndexers = false
        }
    }
    
    func toggleSearchIndexer(_ indexer: ProwlarrIndexer) {
        if selectedSearchIndexerIDs.contains(indexer.id) {
            selectedSearchIndexerIDs.remove(indexer.id)
        } else {
            selectedSearchIndexerIDs.insert(indexer.id)
        }
    }
    
    func selectAllSearchIndexers() {
        selectedSearchIndexerIDs = Set(availableSearchIndexers.map(\.id))
    }
    
    func deselectAllSearchIndexers() {
        selectedSearchIndexerIDs.removeAll()
    }
    
    func search(query: String) async {
        guard let prowlarrServer = prowlarrManager.activeServer else {
            handleError(AppError.serverNotConfigured)
            return
        }
        
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty else {
            self.originalResults = []
            self.allIndexers = []
            self.selectedIndexerIDs = []
            self.applyFiltersAndSorting()
            self.hasSearched = false
            return
        }
        
        isLoading = true
        hasSearched = true
        
        do {
            if loadedSearchIndexerServerID != prowlarrServer.id || (availableSearchIndexers.isEmpty && indexerLoadError == nil) {
                await loadAvailableSearchIndexers()
            }
            
            let shouldConstrainSearchIndexers = loadedSearchIndexerServerID == prowlarrServer.id && !availableSearchIndexers.isEmpty
            
            if shouldConstrainSearchIndexers && selectedSearchIndexerIDs.isEmpty {
                self.originalResults = []
                self.allIndexers = []
                self.selectedIndexerIDs = []
                self.applyFiltersAndSorting()
                self.searchHistoryManager.addSearch(trimmedQuery)
                self.isLoading = false
                return
            }
            
            let results = try await apiService.search(
                query: trimmedQuery,
                on: prowlarrServer,
                selectedIndexerIDs: shouldConstrainSearchIndexers ? selectedSearchIndexerIDs : nil
            )
            self.originalResults = results
            self.allIndexers = Array(Set(results.map { $0.indexer })).sorted()
            self.selectedIndexerIDs = []
            self.applyFiltersAndSorting()
            self.searchHistoryManager.addSearch(trimmedQuery)
            self.isLoading = false
        } catch {
            handleError(error)
        }
    }
    
    func selectSortOption(_ option: SortOption) {
        if activeSortDescriptor.option == option {
            activeSortDescriptor.direction.toggle()
        } else {
            activeSortDescriptor.option = option
            activeSortDescriptor.direction = .descending
        }
    }
    
    func applyFiltersAndSorting() {
        var processedResults = originalResults
        
        let sortDirection = activeSortDescriptor.direction
        
        switch activeSortDescriptor.option {
        case .default:
            break
        case .seeders:
            processedResults.sort {
                sortDirection == .descending ? $0.seeders > $1.seeders : $0.seeders < $1.seeders
            }
        case .size:
            processedResults.sort {
                sortDirection == .descending ? $0.size > $1.size : $0.size < $1.size
            }
        case .recent:
            let formatter = ISO8601DateFormatter()
            processedResults.sort {
                let date1 = formatter.date(from: $0.publishDate) ?? .distantPast
                let date2 = formatter.date(from: $1.publishDate) ?? .distantPast
                return sortDirection == .descending ? date1 > date2 : date1 < date2
            }
        }
        
        if !selectedIndexerIDs.isEmpty {
            processedResults = processedResults.filter { selectedIndexerIDs.contains($0.indexer) }
        }
        
        searchResults = processedResults
    }
    
    private func handleError(_ error: Error) {
        self.originalResults = []
        self.allIndexers = []
        self.selectedIndexerIDs = []
        self.applyFiltersAndSorting()
        self.errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        self.showError = true
        self.isLoading = false
    }
    
    private func saveSortDescriptor() {
        if let data = try? JSONEncoder().encode(activeSortDescriptor) {
            userDefaults.set(data, forKey: sortDescriptorKey)
        }
    }
    
    private func restoredSearchIndexerSelection(for server: ProwlarrServer, availableIndexers: [ProwlarrIndexer]) -> Set<Int> {
        let availableIDs = Set(availableIndexers.map(\.id))
        let key = selectedSearchIndexerIDsKey(for: server.id)
        
        guard hasSavedSearchIndexerSelection(for: server.id) else {
            return availableIDs
        }
        
        let savedIDs = Set(userDefaults.array(forKey: key) as? [Int] ?? [])
        guard !savedIDs.isEmpty else {
            return []
        }
        
        let matchingIDs = savedIDs.intersection(availableIDs)
        return matchingIDs.isEmpty ? availableIDs : matchingIDs
    }
    
    private func updateSelectedSearchIndexerIDs(_ ids: Set<Int>, persist: Bool = true) {
        let previousValue = shouldPersistSearchIndexerSelection
        shouldPersistSearchIndexerSelection = persist
        selectedSearchIndexerIDs = ids
        shouldPersistSearchIndexerSelection = previousValue
    }
    
    private func saveSearchIndexerSelection() {
        guard let serverID = prowlarrManager.activeServer?.id else { return }
        userDefaults.set(Array(selectedSearchIndexerIDs).sorted(), forKey: selectedSearchIndexerIDsKey(for: serverID))
    }
    
    private func hasSavedSearchIndexerSelection(for serverID: UUID) -> Bool {
        userDefaults.object(forKey: selectedSearchIndexerIDsKey(for: serverID)) != nil
    }
    
    private func selectedSearchIndexerIDsKey(for serverID: UUID) -> String {
        "\(selectedSearchIndexerIDsKeyPrefix)_\(serverID.uuidString)"
    }
}
