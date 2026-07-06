import SwiftUI

struct SortMenu<T: SortOptionable>: View {
    @Binding var activeSortOption: T
    let title: String

    var body: some View {
        Menu {
            Picker(title, selection: $activeSortOption) {
                ForEach(Array(T.allCases), id: \.self) { option in
                    Label {
                        Text(LocalizedStringKey(option.rawValue))
                    } icon: {
                        Image(systemName: option.systemImage)
                    }
                    .tag(option)
                    .accessibilityIdentifier("sort_option_\(option.rawValue)")
                }
            }
        } label: {
            Label {
                Text(LocalizedStringKey(activeSortOption.rawValue))
            } icon: {
                Image(systemName: activeSortOption.systemImage)
            }
        }
    }
}
