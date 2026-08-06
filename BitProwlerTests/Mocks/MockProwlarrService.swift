import Foundation
@testable import BitProwler

final class MockProwlarrService: ProwlarrAPIService {
    var indexersToReturn: [ProwlarrIndexer] = []
    var searchResultToReturn: [TorrentResult] = []
    var errorToThrow: Error?
    var connectionTestResult = true
    var lastSelectedIndexerIDs: Set<Int>?
    var fetchIndexersCallCount = 0
    var searchCallCount = 0
    
    func fetchIndexers(on server: ProwlarrServer) async throws -> [ProwlarrIndexer] {
        fetchIndexersCallCount += 1
        if let error = errorToThrow {
            throw error
        }
        return indexersToReturn
    }
    
    func search(query: String, on server: ProwlarrServer, selectedIndexerIDs: Set<Int>?) async throws -> [TorrentResult] {
        searchCallCount += 1
        lastSelectedIndexerIDs = selectedIndexerIDs
        
        if let error = errorToThrow {
            throw error
        }
        
        guard let selectedIndexerIDs, !indexersToReturn.isEmpty else {
            return searchResultToReturn
        }
        
        let selectedIndexerNames = Set(indexersToReturn
            .filter { selectedIndexerIDs.contains($0.id) }
            .map(\.name))
        
        return searchResultToReturn.filter { selectedIndexerNames.contains($0.indexer) }
    }
    
    func search(query: String, on server: ProwlarrServer) async throws -> [TorrentResult] {
        try await search(query: query, on: server, selectedIndexerIDs: nil)
    }
    
    func testConnection(to server: ProwlarrServer) async -> Bool {
        return connectionTestResult
    }
}
