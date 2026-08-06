import Testing
import Foundation
@testable import BitProwler

@MainActor
struct SearchViewModelTests {
    
    var mockService: MockProwlarrService
    var mockManager: GenericServerManager<ProwlarrServer>
    var historyManager: SearchHistoryManager
    var viewModel: SearchViewModel
    var testDefaults: UserDefaults
    
    init() {
        mockService = MockProwlarrService()
        
        testDefaults = UserDefaults(suiteName: "SearchViewModelTests")!
        testDefaults.removePersistentDomain(forName: "SearchViewModelTests")
        
        let mockKeychain = MockKeychain()
        
        mockManager = GenericServerManager(
            keychainService: mockKeychain,
            userDefaults: testDefaults
        )
        
        historyManager = SearchHistoryManager(userDefaults: testDefaults)
        
        viewModel = SearchViewModel(
            apiService: mockService,
            prowlarrManager: mockManager,
            searchHistoryManager: historyManager,
            userDefaults: testDefaults
        )
        
        let server = ProwlarrServer(name: "Test", url: "http://test", apiKey: "123")
        mockManager.addServer(server)
    }
    
    @Test func searchSuccess() async {
        let mockResult = TorrentResult(
            id: "guid",
            title: "Ubuntu",
            size: 100,
            seeders: 10,
            leechers: 0,
            downloadUrl: nil,
            magnetUrl: nil,
            infoUrl: nil,
            indexer: "Test",
            publishDate: "2025-01-01"
        )
        mockService.searchResultToReturn = [mockResult]
        
        await viewModel.search(query: "Ubuntu")
        
        #expect(viewModel.searchResults.count == 1)
        #expect(viewModel.searchResults.first?.title == "Ubuntu")
        #expect(viewModel.isLoading == false)
        #expect(viewModel.showError == false)
        #expect(historyManager.searches.contains("Ubuntu"))
    }
    
    @Test func searchFailure() async {
        mockService.errorToThrow = AppError.httpError(statusCode: 401)
        
        await viewModel.search(query: "ErrorQuery")
        
        #expect(viewModel.searchResults.isEmpty)
        #expect(viewModel.showError == true)
        #expect(viewModel.errorMessage != nil)
    }
    
    @Test func emptyQueryDoesNotTriggerSearch() async {
        await viewModel.search(query: "   ")
        #expect(viewModel.hasSearched == false)
    }
    
    @Test func loadingSearchIndexersSelectsAllByDefault() async {
        mockService.indexersToReturn = [
            ProwlarrIndexer(id: 1, name: "LinuxTracker"),
            ProwlarrIndexer(id: 2, name: "DebianCDs")
        ]
        
        await viewModel.loadAvailableSearchIndexers()
        
        #expect(viewModel.availableSearchIndexers.map(\.name) == ["DebianCDs", "LinuxTracker"])
        #expect(viewModel.selectedSearchIndexerIDs == [1, 2])
        #expect(viewModel.selectedSearchIndexerCount == 2)
    }
    
    @Test func searchUsesSelectedSearchIndexers() async {
        mockService.indexersToReturn = [
            ProwlarrIndexer(id: 1, name: "LinuxTracker"),
            ProwlarrIndexer(id: 2, name: "DebianCDs")
        ]
        mockService.searchResultToReturn = [
            TorrentResult(id: "1", title: "Ubuntu", size: 100, seeders: 10, leechers: 0, downloadUrl: nil, magnetUrl: nil, infoUrl: nil, indexer: "LinuxTracker", publishDate: "2025-01-01"),
            TorrentResult(id: "2", title: "Debian", size: 100, seeders: 8, leechers: 0, downloadUrl: nil, magnetUrl: nil, infoUrl: nil, indexer: "DebianCDs", publishDate: "2025-01-01")
        ]
        
        await viewModel.loadAvailableSearchIndexers()
        viewModel.toggleSearchIndexer(ProwlarrIndexer(id: 2, name: "DebianCDs"))
        await viewModel.search(query: "Linux")
        
        #expect(mockService.lastSelectedIndexerIDs == [1])
        #expect(viewModel.searchResults.map(\.title) == ["Ubuntu"])
    }
    
    @Test func searchIndexerSelectionPersistsForServer() async {
        mockService.indexersToReturn = [
            ProwlarrIndexer(id: 1, name: "LinuxTracker"),
            ProwlarrIndexer(id: 2, name: "DebianCDs"),
            ProwlarrIndexer(id: 3, name: "FedoraTorrents")
        ]
        
        await viewModel.loadAvailableSearchIndexers()
        viewModel.toggleSearchIndexer(ProwlarrIndexer(id: 2, name: "DebianCDs"))
        
        let restoredViewModel = SearchViewModel(
            apiService: mockService,
            prowlarrManager: mockManager,
            searchHistoryManager: historyManager,
            userDefaults: testDefaults
        )
        
        await restoredViewModel.loadAvailableSearchIndexers()
        
        #expect(restoredViewModel.selectedSearchIndexerIDs == [1, 3])
    }
    
    @Test func defaultSearchIndexerSelectionDoesNotPersistUntilChanged() async {
        mockService.indexersToReturn = [
            ProwlarrIndexer(id: 1, name: "LinuxTracker"),
            ProwlarrIndexer(id: 2, name: "DebianCDs")
        ]
        
        await viewModel.loadAvailableSearchIndexers()
        
        mockService.indexersToReturn = [
            ProwlarrIndexer(id: 1, name: "LinuxTracker"),
            ProwlarrIndexer(id: 2, name: "DebianCDs"),
            ProwlarrIndexer(id: 3, name: "FedoraTorrents")
        ]
        
        let restoredViewModel = SearchViewModel(
            apiService: mockService,
            prowlarrManager: mockManager,
            searchHistoryManager: historyManager,
            userDefaults: testDefaults
        )
        
        await restoredViewModel.loadAvailableSearchIndexers()
        
        #expect(restoredViewModel.selectedSearchIndexerIDs == [1, 2, 3])
    }
    
    @Test func searchWithNoSelectedIndexersReturnsEmptyResultsWithoutCallingSearch() async {
        mockService.indexersToReturn = [
            ProwlarrIndexer(id: 1, name: "LinuxTracker")
        ]
        mockService.searchResultToReturn = [
            TorrentResult(id: "1", title: "Ubuntu", size: 100, seeders: 10, leechers: 0, downloadUrl: nil, magnetUrl: nil, infoUrl: nil, indexer: "LinuxTracker", publishDate: "2025-01-01")
        ]
        
        await viewModel.loadAvailableSearchIndexers()
        viewModel.deselectAllSearchIndexers()
        await viewModel.search(query: "Ubuntu")
        
        #expect(mockService.searchCallCount == 0)
        #expect(viewModel.searchResults.isEmpty)
        #expect(viewModel.hasSearched)
    }
}
