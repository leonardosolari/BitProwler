import Testing
@testable import BitProwler

struct SortOptionTests {
    
    @Test func sortOptionProperties() {
        for option in SortOption.allCases {
            #expect(!option.id.isEmpty)
            #expect(!option.rawValue.isEmpty)
            #expect(!option.systemImage.isEmpty)
        }
    }
    
    @Test func torrentSortOptionProperties() {
        for option in TorrentSortOption.allCases {
            #expect(!option.id.isEmpty)
            #expect(!option.rawValue.isEmpty)
            #expect(!option.apiKey.isEmpty)
            #expect(!option.systemImage.isEmpty)
        }
    }
    
    @Test func sortDirectionToggle() {
        var direction = SortDirection.ascending
        
        direction.toggle()
        #expect(direction == .descending)
        
        direction.toggle()
        #expect(direction == .ascending)
    }
}
