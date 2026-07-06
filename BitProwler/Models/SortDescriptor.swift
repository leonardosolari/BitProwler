import Foundation

enum SortDirection: Codable {
    case ascending
    case descending
    
    mutating func toggle() {
        self = (self == .ascending) ? .descending : .ascending
    }
}

struct SortDescriptor<T: Codable & Equatable>: Codable, Equatable {
    var option: T
    var direction: SortDirection
}
