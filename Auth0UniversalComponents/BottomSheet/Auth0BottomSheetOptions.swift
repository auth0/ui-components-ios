import SwiftUI

/// One choice in a sheet of choices: an icon, a title, a line under it, and what happens when it is picked.
///
/// The words are the caller's, like everything in a sheet. A row that cannot be used right now is `isEnabled = false`:
/// it stays, dimmed, so the user sees why a way is not on offer.
struct Auth0BottomSheetOption: Identifiable {
    let id: String
    /// An SF Symbol.
    let systemImage: String
    let title: Text
    let subtitle: Text?
    var isEnabled = true
    let action: () -> Void
}

/// The rows of a sheet of choices, with a divider between them. Put it in an `Auth0BottomSheet` with no footer:
///
/// ```swift
/// Auth0BottomSheet(title: Text("Try another way")) {
///     Auth0BottomSheetOptions([
///         Auth0BottomSheetOption(id: "call", systemImage: "phone", title: Text("Call me"), subtitle: nil) { call() },
///         Auth0BottomSheetOption(id: "edit", systemImage: "pencil", title: Text("Edit"), subtitle: nil) { edit() }
///     ])
/// }
/// ```
///
/// The caller closes the sheet in the option's `action`, then does what the option means; the sheet itself never acts
/// just because it opened or closed.
struct Auth0BottomSheetOptions: View {
    let options: [Auth0BottomSheetOption]

    @Environment(\.auth0Theme) private var theme

    init(_ options: [Auth0BottomSheetOption]) {
        self.options = options
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.element.id) { index, option in
                row(option)
                if BottomSheetBehavior.showsDivider(after: index, of: options.count) {
                    Divider().overlay(theme.colors.border.subtle)
                }
            }
        }
    }

    private func row(_ option: Auth0BottomSheetOption) -> some View {
        Button(action: option.action) {
            HStack(spacing: theme.spacing.md) {
                Image(systemName: option.systemImage)
                    .imageScale(.large)
                    .foregroundStyle(theme.colors.text.bold)
                    .frame(width: theme.sizes.iconMedium)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: theme.spacing.xxs) {
                    option.title
                        .auth0TextStyle(theme.typography.label)
                        .foregroundStyle(theme.colors.text.bold)
                    if let subtitle = option.subtitle {
                        subtitle
                            .auth0TextStyle(theme.typography.helper)
                            .foregroundStyle(theme.colors.text.regular)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, theme.spacing.sm)
            .frame(minHeight: BottomSheetBehavior.closeTargetSize)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!option.isEnabled)
        .opacity(option.isEnabled ? 1 : BottomSheetBehavior.lockedOpacity)
    }
}
