import SwiftUI

struct SearchResultSortMenu: View {
    @ObservedObject var viewModel: SearchViewModel

    var body: some View {
        Menu {
            ForEach(SortOption.allCases, id: \.self) { option in
                Button(action: {
                    viewModel.selectSortOption(option)
                }) {
                    Label {
                        Text(LocalizedStringKey(option.rawValue))
                    } icon: {
                        if viewModel.activeSortDescriptor.option == option {
                            Image(systemName: viewModel.activeSortDescriptor.direction.systemImage)
                        }
                    }
                }
                .accessibilityIdentifier("sort_option_\(option.rawValue)")
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: viewModel.activeSortDescriptor.option.systemImage)
                Text(LocalizedStringKey(viewModel.activeSortDescriptor.option.rawValue))
                Image(systemName: viewModel.activeSortDescriptor.direction.systemImage)
                    .font(.caption.bold())
            }
            .font(.subheadline)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.accentColor.opacity(0.1))
            .cornerRadius(8)
        }
        .accessibilityIdentifier("sort_menu_button")
    }
}

private extension SortDirection {
    var systemImage: String {
        switch self {
        case .ascending:
            return "chevron.up"
        case .descending:
            return "chevron.down"
        }
    }
}
