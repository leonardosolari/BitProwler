import Foundation

struct RecentPath: Codable, Identifiable, Hashable { 
    let id: UUID
    let path: String
    var lastUsed: Date
    
    init(path: String) {
        self.id = UUID()
        self.path = path
        self.lastUsed = Date()
    }
}
