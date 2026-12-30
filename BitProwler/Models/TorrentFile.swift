import Foundation

struct TorrentFile: Identifiable, Codable, Equatable {
    let index: Int
    let name: String
    let size: Int64
    let progress: Double
    var priority: Int
    let availability: Double?
    let isSeed: Bool?
    let pieceRange: [Int]?
    
    var id: Int { index }
    
    enum CodingKeys: String, CodingKey {
        case index, name, size, progress, priority
        case availability
        case isSeed = "is_seed"
        case pieceRange = "piece_range"
    }
    
    init(index: Int, name: String, size: Int64, progress: Double, priority: Int,
         availability: Double? = nil, isSeed: Bool? = nil, pieceRange: [Int]? = nil) {
        self.index = index
        self.name = name
        self.size = size
        self.progress = progress
        self.priority = priority
        self.availability = availability
        self.isSeed = isSeed
        self.pieceRange = pieceRange
    }
}
