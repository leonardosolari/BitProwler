import Foundation

enum TorrentSource {
    case url(String)
    case file(data: Data, filename: String)
}
