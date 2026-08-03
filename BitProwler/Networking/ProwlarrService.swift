import Foundation

class ProwlarrService: BaseNetworkService, ProwlarrAPIService {
    private let searchPageSize = 100
    
    override init(urlSession: URLSession = .shared) {
        super.init(urlSession: urlSession)
    }
    
    func search(query: String, on server: ProwlarrServer) async throws -> [TorrentResult] {
        let indexers = try await fetchSearchableIndexers(on: server)
        guard !indexers.isEmpty else { return [] }
        
        var allResults: [TorrentResult] = []
        var firstError: Error?
        
        for indexer in indexers {
            do {
                let indexerResults = try await searchAllPages(query: query, on: server, indexer: indexer)
                allResults.append(contentsOf: indexerResults)
            } catch {
                if firstError == nil {
                    firstError = error
                }
            }
        }
        
        if allResults.isEmpty, let firstError {
            throw firstError
        }
        
        return allResults
    }
    
    private func fetchSearchableIndexers(on server: ProwlarrServer) async throws -> [ProwlarrIndexer] {
        let url = try buildURL(from: server.url, path: "api/v1/indexer")
        
        var request = URLRequest(url: url)
        request.setValue(server.apiKey, forHTTPHeaderField: "X-Api-Key")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        
        let (data, _) = try await performRequest(request)
        
        do {
            let indexers = try JSONDecoder().decode([ProwlarrIndexer].self, from: data)
            return indexers.filter { $0.enable && $0.supportsSearch }
        } catch {
            throw AppError.decodingError(underlyingError: error)
        }
    }
    
    private func searchAllPages(query: String, on server: ProwlarrServer, indexer: ProwlarrIndexer) async throws -> [TorrentResult] {
        var offset = 0
        var results: [TorrentResult] = []
        var seenPageSignatures = Set<String>()
        
        while true {
            let page = try await searchPage(
                query: query,
                on: server,
                indexerId: indexer.id,
                limit: searchPageSize,
                offset: offset
            )
            
            guard !page.isEmpty else { break }
            
            let pageSignature = page
                .map { "\($0.indexer)|\($0.id)|\($0.title)|\($0.size)" }
                .joined(separator: "\u{1F}")
            
            guard seenPageSignatures.insert(pageSignature).inserted else { break }
            
            results.append(contentsOf: page)
            
            guard indexer.supportsPagination, page.count >= searchPageSize else { break }
            offset += searchPageSize
        }
        
        return results
    }
    
    private func searchPage(query: String, on server: ProwlarrServer, indexerId: Int, limit: Int, offset: Int) async throws -> [TorrentResult] {
        let url = try buildURL(from: server.url, path: "api/v1/search", queryItems: [
            URLQueryItem(name: "query", value: query),
            URLQueryItem(name: "type", value: "search"),
            URLQueryItem(name: "indexerIds", value: "\(indexerId)"),
            URLQueryItem(name: "limit", value: "\(limit)"),
            URLQueryItem(name: "offset", value: "\(offset)")
        ])
        
        var request = URLRequest(url: url)
        request.setValue(server.apiKey, forHTTPHeaderField: "X-Api-Key")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        
        let (data, _) = try await performRequest(request)
        
        do {
            return try JSONDecoder().decode([TorrentResult].self, from: data)
        } catch {
            throw AppError.decodingError(underlyingError: error)
        }
    }
    
    func testConnection(to server: ProwlarrServer) async -> Bool {
        do {
            let url = try buildURL(from: server.url, path: "api/v1/system/status")
            var request = URLRequest(url: url)
            request.setValue(server.apiKey, forHTTPHeaderField: "X-Api-Key")
            _ = try await performRequest(request)
            return true
        } catch {
            return false
        }
    }
}

private struct ProwlarrIndexer: Decodable {
    let id: Int
    let name: String
    let enable: Bool
    let supportsSearch: Bool
    let supportsPagination: Bool
    
    enum CodingKeys: String, CodingKey {
        case id
        case name
        case enable
        case supportsSearch
        case supportsPagination
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        
        id = try container.decode(Int.self, forKey: .id)
        name = (try? container.decode(String.self, forKey: .name)) ?? "\(id)"
        enable = (try? container.decode(Bool.self, forKey: .enable)) ?? true
        supportsSearch = (try? container.decode(Bool.self, forKey: .supportsSearch)) ?? true
        supportsPagination = (try? container.decode(Bool.self, forKey: .supportsPagination)) ?? true
    }
}
