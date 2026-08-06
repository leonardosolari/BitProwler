import Testing
import Foundation
@testable import BitProwler

@MainActor
@Suite(.serialized)
struct ProwlarrIntegrationTests {
    
    let prowlarrService: ProwlarrService
    
    init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProwlarrMockURLProtocol.self]
        let mockSession = URLSession(configuration: configuration)
        
        self.prowlarrService = ProwlarrService(urlSession: mockSession)
    }
    
    @Test func searchParsing() async throws {
        let indexersResponse = """
        [
            {
                "id": 1,
                "name": "LinuxTracker",
                "enable": true,
                "supportsSearch": true,
                "supportsPagination": false
            }
        ]
        """.data(using: .utf8)!
        
        let searchResponse = """
        [
            {
                "guid": "magnet:?xt=urn:btih:123456",
                "title": "Ubuntu 24.04 LTS",
                "size": 4500000000,
                "seeders": 1500,
                "leechers": 50,
                "indexer": "LinuxTracker",
                "publishDate": "2025-01-01T12:00:00Z",
                "infoUrl": "https://linux.org"
            }
        ]
        """.data(using: .utf8)!
        
        ProwlarrMockURLProtocol.requestHandler = { request in
            guard let url = request.url else {
                throw URLError(.badURL)
            }
            
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
            
            if url.path.contains("/api/v1/indexer") {
                return (response, indexersResponse)
            }
            
            guard url.path.contains("/api/v1/search") else {
                throw URLError(.badURL)
            }
            
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
            let queryItems = components?.queryItems ?? []
            #expect(queryItems.first(where: { $0.name == "indexerIds" })?.value == "1")
            #expect(queryItems.first(where: { $0.name == "limit" })?.value == "100")
            #expect(queryItems.first(where: { $0.name == "offset" })?.value == "0")
            
            return (response, searchResponse)
        }
        
        let server = ProwlarrServer(name: "Test", url: "http://prowlarr.local", apiKey: "key")
        let results = try await prowlarrService.search(query: "Ubuntu", on: server)
        
        #expect(results.count == 1)
        #expect(results.first?.title == "Ubuntu 24.04 LTS")
    }
    
    @Test func searchQueriesEachEnabledIndexerAndKeepsCrossIndexerMatches() async throws {
        let indexersResponse = """
        [
            {
                "id": 1,
                "name": "BitMagnet",
                "enable": true,
                "supportsSearch": true,
                "supportsPagination": false
            },
            {
                "id": 2,
                "name": "TheRARBG",
                "enable": true,
                "supportsSearch": true,
                "supportsPagination": false
            },
            {
                "id": 3,
                "name": "DisabledIndexer",
                "enable": false,
                "supportsSearch": true,
                "supportsPagination": false
            }
        ]
        """.data(using: .utf8)!
        
        let bitMagnetResponse = """
        [
            {
                "guid": "shared-guid",
                "title": "Disclosure Day 2026 BitMagnet",
                "size": 1000,
                "seeders": 12,
                "leechers": 1,
                "indexer": "BitMagnet",
                "publishDate": "2025-01-01T12:00:00Z"
            }
        ]
        """.data(using: .utf8)!
        
        let rarbgResponse = """
        [
            {
                "guid": "shared-guid",
                "title": "Disclosure Day 2026 TheRARBG",
                "size": 1000,
                "seeders": 15,
                "leechers": 2,
                "indexer": "TheRARBG",
                "publishDate": "2025-01-01T12:00:00Z"
            }
        ]
        """.data(using: .utf8)!
        
        var requestedIndexerIds: [String] = []
        
        ProwlarrMockURLProtocol.requestHandler = { request in
            guard let url = request.url else {
                throw URLError(.badURL)
            }
            
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
            
            if url.path.contains("/api/v1/indexer") {
                return (response, indexersResponse)
            }
            
            guard url.path.contains("/api/v1/search") else {
                throw URLError(.badURL)
            }
            
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
            let indexerId = components?.queryItems?.first(where: { $0.name == "indexerIds" })?.value
            requestedIndexerIds.append(indexerId ?? "")
            
            switch indexerId {
            case "1":
                return (response, bitMagnetResponse)
            case "2":
                return (response, rarbgResponse)
            default:
                throw URLError(.badURL)
            }
        }
        
        let server = ProwlarrServer(name: "Test", url: "http://prowlarr.local", apiKey: "key")
        let results = try await prowlarrService.search(query: "Disclosure day", on: server)
        
        #expect(results.count == 2)
        #expect(Set(results.map(\.indexer)) == ["BitMagnet", "TheRARBG"])
        #expect(requestedIndexerIds == ["1", "2"])
    }
    
    @Test func searchQueriesOnlySelectedIndexers() async throws {
        let indexersResponse = """
        [
            {
                "id": 1,
                "name": "BitMagnet",
                "enable": true,
                "supportsSearch": true,
                "supportsPagination": false
            },
            {
                "id": 2,
                "name": "TheRARBG",
                "enable": true,
                "supportsSearch": true,
                "supportsPagination": false
            }
        ]
        """.data(using: .utf8)!
        
        let selectedIndexerResponse = """
        [
            {
                "guid": "selected-guid",
                "title": "Selected Result",
                "size": 1000,
                "seeders": 15,
                "leechers": 2,
                "indexer": "TheRARBG",
                "publishDate": "2025-01-01T12:00:00Z"
            }
        ]
        """.data(using: .utf8)!
        
        var requestedIndexerIds: [String] = []
        
        ProwlarrMockURLProtocol.requestHandler = { request in
            guard let url = request.url else {
                throw URLError(.badURL)
            }
            
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
            
            if url.path.contains("/api/v1/indexer") {
                return (response, indexersResponse)
            }
            
            guard url.path.contains("/api/v1/search") else {
                throw URLError(.badURL)
            }
            
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
            let indexerId = components?.queryItems?.first(where: { $0.name == "indexerIds" })?.value
            requestedIndexerIds.append(indexerId ?? "")
            
            #expect(indexerId == "2")
            return (response, selectedIndexerResponse)
        }
        
        let server = ProwlarrServer(name: "Test", url: "http://prowlarr.local", apiKey: "key")
        let results = try await prowlarrService.search(query: "Disclosure day", on: server, selectedIndexerIDs: [2])
        
        #expect(results.count == 1)
        #expect(results.first?.indexer == "TheRARBG")
        #expect(requestedIndexerIds == ["2"])
    }
    
    @Test func serverError() async {
        let indexersResponse = """
        [
            {
                "id": 1,
                "name": "LinuxTracker",
                "enable": true,
                "supportsSearch": true,
                "supportsPagination": false
            }
        ]
        """.data(using: .utf8)!
        
        ProwlarrMockURLProtocol.requestHandler = { request in
            let url = request.url!
            
            if url.path.contains("/api/v1/indexer") {
                let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
                return (response, indexersResponse)
            }
            
            let response = HTTPURLResponse(url: url, statusCode: 500, httpVersion: nil, headerFields: nil)!
            return (response, Data())
        }
        
        let server = ProwlarrServer(name: "Test", url: "http://prowlarr.local", apiKey: "key")
        
        await #expect(throws: AppError.httpError(statusCode: 500)) {
            try await prowlarrService.search(query: "Ubuntu", on: server)
        }
    }
    
    @Test func connectionTestSuccess() async {
        ProwlarrMockURLProtocol.requestHandler = { request in
            guard let url = request.url, url.absoluteString.contains("/api/v1/system/status") else {
                throw URLError(.badURL)
            }
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, Data())
        }
        
        let server = ProwlarrServer(name: "Test", url: "http://prowlarr.local", apiKey: "key")
        let result = await prowlarrService.testConnection(to: server)
        
        #expect(result == true)
    }
    
    @Test func connectionTestFailure() async {
        ProwlarrMockURLProtocol.requestHandler = { request in
            let url = request.url!
            let response = HTTPURLResponse(url: url, statusCode: 401, httpVersion: nil, headerFields: nil)!
            return (response, Data())
        }
        
        let server = ProwlarrServer(name: "Test", url: "http://prowlarr.local", apiKey: "wrong_key")
        let result = await prowlarrService.testConnection(to: server)
        
        #expect(result == false)
    }
}
