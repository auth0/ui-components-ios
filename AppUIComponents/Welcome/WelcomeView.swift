import SwiftUI
import Auth0UniversalComponents

struct WelcomeView: View {

    // MARK: - Properties
    @StateObject private var viewModel: WelcomeViewModel
    @State private var tileHeight: CGFloat = 0

    // MARK: - Router
    @EnvironmentObject var router: Router<SampleAppRoute>
    /// "Account created", when Welcome follows a sign-up.
    @EnvironmentObject private var toastCenter: ToastCenter

    // MARK: - Theme
    @Environment(\.auth0Theme) private var theme

    // MARK: - Init
    init(viewModel: WelcomeViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    // MARK: - Main body
    var body: some View {
        VStack(alignment: .center, spacing: theme.spacing.md) {

            headerView()

            makeAvailableOptionsList()

            logoutButton()
            
            Spacer()
        }
        .padding(.horizontal, theme.spacing.xl)
        .padding(.top, theme.spacing.xxl)
        #if !os(macOS)
        .navigationBarBackButtonHidden()
        #endif
        .background(theme.colors.background.layerBase.ignoresSafeArea())
        // Nothing here takes input. Pushed while the keyboard of the code screen is still going down, it would
        // otherwise keep the keyboard's height as a bottom inset.
        .ignoresSafeArea(.keyboard)
        .auth0Toast($toastCenter.message)
    }

    // MARK: - Header View
    @ViewBuilder
    private func headerView() -> some View {
        VStack(spacing: theme.spacing.xs) {
            Text("Hi, \(viewModel.userName)")
                .auth0TextStyle(theme.typography.displayMedium)
                .foregroundStyle(theme.colors.text.bold)
                .frame(maxWidth: .infinity, alignment: .topLeading)

            Text("Discover how to utilize auth0's powerful native SDK and account API in this app.")
                .auth0TextStyle(theme.typography.body)
                .foregroundStyle(theme.colors.text.regular)
                .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }

    @ViewBuilder
    private func makeAvailableOptionsList() -> some View {
        let columns = [
            GridItem(.flexible()),
            GridItem(.flexible())
        ]

        ScrollView(showsIndicators: false) {
            LazyVGrid(columns: columns, spacing: theme.spacing.md) {
                ForEach(viewModel.options.indices, id: \.self) { index in
                    let isLastRow = index / 2 == (viewModel.options.count - 1) / 2
                    optionTile(for: $viewModel.options[index], isLastRow: isLastRow)
                }
            }
            .padding(theme.spacing.xxs)
        }
        .fixedSize(horizontal: false, vertical: true)
        .onPreferenceChange(TileHeightKey.self) { tileHeight = $0 }
    }

    // MARK: - Option Tile
    @ViewBuilder
    private func optionTile(for item: Binding<WelcomeOptionsModel>, isLastRow: Bool = false) -> some View {
        let isAvailable = item.route.wrappedValue != nil

        VStack(alignment: .leading, spacing: 0) {
            Image(item.icon.wrappedValue, bundle: .main)
                .renderingMode(.template)
                .foregroundStyle(theme.colors.background.primary)
                .padding(theme.spacing.xxs)
                .frame(width: theme.sizes.iconLarge, height: theme.sizes.iconLarge)

            // Flexible gap: collapses to minLength on natural height,
            // expands to push the title to the bottom when a uniform
            // height is enforced across all tiles.
            Spacer(minLength: theme.spacing.lg)

            Text(item.title.wrappedValue)
                .auth0TextStyle(theme.typography.title)
                .foregroundStyle(theme.colors.text.bold)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(theme.spacing.lg)
        // On the first pass tileHeight is 0 so tiles render at their natural
        // height. Once the PreferenceKey reports the maximum, all tiles are
        // given that fixed height so the Spacer can push the title to the bottom.
        .frame(maxWidth: .infinity, minHeight: tileHeight > 0 ? tileHeight : nil)
        .contentShape(Rectangle())
        .background(theme.colors.background.layerMedium)
        .cornerRadius(theme.radius.large)
        .overlay {
            RoundedRectangle(cornerRadius: theme.radius.large)
                .inset(by: 0.5)
                .stroke(theme.colors.border.regular, lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.04), radius: 3, x: 0, y: 1)
        .opacity(isAvailable ? 1 : 0.4)
        .disabled(!isAvailable)
        .onTapGesture {
            guard let route = item.route.wrappedValue else { return }
            router.navigate(to: route)
        }
        .background(
            GeometryReader { geo in
                Color.clear.preference(key: TileHeightKey.self, value: geo.size.height)
            }
        )
    }

    @ViewBuilder
    private func logoutButton() -> some View {
        Button {
            viewModel.performLogout {
                // Back to Login Options, whatever is stacked between it and Welcome (Embedded Login, right after a
                // sign-in in this run).
                while router.path.count > 1 { router.pop() }
            }
        } label: {
            Text("Log out")
                .auth0TextStyle(theme.typography.label)
                .foregroundStyle(theme.colors.text.bold)
                .frame(maxWidth: .infinity, alignment: .center)
                .frame(height: theme.sizes.buttonHeight)
        }
    }
}

private struct TileHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}
