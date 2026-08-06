import Foundation

struct ProwlarrIndexer: Identifiable, Decodable, Equatable, Hashable {
    let id: Int
    let name: String
    let enable: Bool
    let supportsSearch: Bool
    let supportsPagination: Bool
    
    var isSearchable: Bool {
        enable && supportsSearch
    }
    
    enum CodingKeys: String, CodingKey {
        case id
        case name
        case enable
        case supportsSearch
        case supportsPagination
    }
    
    init(id: Int, name: String, enable: Bool = true, supportsSearch: Bool = true, supportsPagination: Bool = true) {
        self.id = id
        self.name = name
        self.enable = enable
        self.supportsSearch = supportsSearch
        self.supportsPagination = supportsPagination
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

protocol ProwlarrAPIService {
    func fetchIndexers(on server: ProwlarrServer) async throws -> [ProwlarrIndexer]
    func search(query: String, on server: ProwlarrServer, selectedIndexerIDs: Set<Int>?) async throws -> [TorrentResult]
    func testConnection(to server: ProwlarrServer) async -> Bool
}

extension ProwlarrAPIService {
    func search(query: String, on server: ProwlarrServer) async throws -> [TorrentResult] {
        try await search(query: query, on: server, selectedIndexerIDs: nil)
    }
}

protocol QBittorrentAPIService {
    func getTorrents(on server: QBittorrentServer, filter: String?, sort: String?) async throws -> [QBittorrentTorrent]
    func addTorrent(url: String, on server: QBittorrentServer) async throws
    func addTorrent(from source: TorrentSource, savePath: String, on server: QBittorrentServer) async throws
    func performAction(_ action: TorrentAction, for torrent: QBittorrentTorrent, on server: QBittorrentServer, location: String?, deleteFiles: Bool, forceStart: Bool?) async throws
    func setFilePriority(for torrent: QBittorrentTorrent, on server: QBittorrentServer, fileIds: [String], priority: Int) async throws
    func getFiles(for torrent: QBittorrentTorrent, on server: QBittorrentServer) async throws -> [TorrentFile]
    func testConnection(to server: QBittorrentServer) async -> Bool
}
