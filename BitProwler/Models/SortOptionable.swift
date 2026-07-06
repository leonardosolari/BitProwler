import Foundation

protocol SortOptionable: RawRepresentable, CaseIterable, Identifiable, Hashable where RawValue == String {
    var systemImage: String { get }
}
