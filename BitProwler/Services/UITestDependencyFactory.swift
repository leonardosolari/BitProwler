import Foundation

#if UITESTING
struct SearchAndAddMockPayload: Decodable {
    let searchResults: [TorrentResult]
    let torrentToAdd: QBittorrentTorrent
}

enum UITestScenario: String {
    case coldStart
    case searchSuccessWithResults
    case searchWithNoResults
    case searchError
    case torrentsSuccess
    case torrentsEmpty
    case torrentsError
    case searchAndAddSuccess
    case addTorrentFromFile
    
    init(from arguments: [String]) {
        let scenarioValue = arguments.first { $0.starts(with: "-testScenario") }?
            .split(separator: "=")
            .last
            .map(String.init)
        
        self = UITestScenario(rawValue: scenarioValue ?? "coldStart") ?? .coldStart
    }
}

enum UITestDependencyFactory {
    static func setupServers(
        from arguments: [String],
        prowlarrManager: GenericServerManager<ProwlarrServer>,
        qbittorrentManager: GenericServerManager<QBittorrentServer>
    ) {
        guard let serverConfig = arguments.first(where: { $0.starts(with: "-configureServers") })?
            .split(separator: "=").last else {
            return
        }
        
        let servers = serverConfig.split(separator: ",")
        
        if servers.contains("prowlarr") {
            let server = ProwlarrServer(name: "Mock Prowlarr", url: "http://prowlarr.test", apiKey: "123")
            prowlarrManager.addServer(server)
        }
        
        if servers.contains("qbittorrent") {
            let server = QBittorrentServer(name: "Mock qBittorrent", url: "http://qb.test", username: "admin", password: "password")
            qbittorrentManager.addServer(server)
        }
    }
    
    static func createMockServices(for scenario: UITestScenario, from arguments: [String]) -> (ProwlarrAPIService, QBittorrentAPIService) {
        let prowlarrStub = StubProwlarrService()
        let qbittorrentStub = StubQBittorrentService()
        
        let mockDataFile = arguments.first { $0.starts(with: "-mockDataFile") }?
            .split(separator: "=")
            .last
            .map(String.init)
        
        switch scenario {
        case .coldStart:
            break
            
        case .searchSuccessWithResults:
            guard let mockDataFile = mockDataFile else {
                fatalError("-mockDataFile launch argument is required for this scenario.")
            }
            let results: [TorrentResult] = MockDataLoader.load(mockDataFile)
            prowlarrStub.availableIndexers = indexers(from: results)
            prowlarrStub.searchResult = .success(results)
            
        case .searchWithNoResults:
            prowlarrStub.availableIndexers = defaultSearchIndexers()
            prowlarrStub.searchResult = .success([])
            
        case .searchError:
            prowlarrStub.availableIndexers = defaultSearchIndexers()
            prowlarrStub.searchResult = .failure(.networkError(underlyingError: URLError(.notConnectedToInternet)))
            
        case .torrentsSuccess:
            guard let mockDataFile = mockDataFile else {
                fatalError("-mockDataFile launch argument is required for this scenario.")
            }
            let torrents: [QBittorrentTorrent] = MockDataLoader.load(mockDataFile)
            qbittorrentStub.torrents = torrents
            
            let files: [TorrentFile] = MockDataLoader.load("torrent-files")
            qbittorrentStub.files = files
            
        case .torrentsEmpty:
            qbittorrentStub.torrents = []
            
        case .torrentsError:
            qbittorrentStub.errorToReturn = .httpError(statusCode: 500)
            
        case .searchAndAddSuccess:
            guard let mockDataFile = mockDataFile else {
                fatalError("-mockDataFile launch argument is required for this scenario.")
            }
            let payload: SearchAndAddMockPayload = MockDataLoader.load(mockDataFile)
            prowlarrStub.availableIndexers = indexers(from: payload.searchResults)
            prowlarrStub.searchResult = .success(payload.searchResults)
            
            if let torrentUrl = payload.searchResults.first?.primaryDownloadLink {
                qbittorrentStub.addableTorrents[torrentUrl] = payload.torrentToAdd
            }
            qbittorrentStub.torrents = []
            
        case .addTorrentFromFile:
            guard let mockDataFile = mockDataFile else {
                fatalError("-mockDataFile launch argument is required for this scenario.")
            }
            let torrentToAdd: QBittorrentTorrent = MockDataLoader.load(mockDataFile)
            qbittorrentStub.torrentFromFile = torrentToAdd
            qbittorrentStub.torrents = []
        }
        
        return (prowlarrStub, qbittorrentStub)
    }
    
    private static func indexers(from results: [TorrentResult]) -> [ProwlarrIndexer] {
        Array(Set(results.map(\.indexer)))
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
            .enumerated()
            .map { offset, name in
                ProwlarrIndexer(id: offset + 1, name: name, supportsPagination: false)
            }
    }
    
    private static func defaultSearchIndexers() -> [ProwlarrIndexer] {
        [
            ProwlarrIndexer(id: 1, name: "LinuxTracker", supportsPagination: false),
            ProwlarrIndexer(id: 2, name: "DebianCDs", supportsPagination: false),
            ProwlarrIndexer(id: 3, name: "FedoraTorrents", supportsPagination: false)
        ]
    }
}
#endif
