import SwiftUI

/// One choice in a sheet of choices: an icon, a title, a line under it, and what happens when it is picked.
///
/// The words are the caller's, like everything in a sheet. A row that cannot be used right now is `isEnabled = false`:
/// it stays, its icon and title dimmed, so the user sees why a way is not on offer from the line under it, which stays
/// readable.
struct Auth0BottomSheetOption: Identifiable {
    let id: String
    /// An SF Symbol.
    let systemImage: String
    let title: Text
    let subtitle: Text?
    var isEnabled = true
    /// Whether picking the row closes the sheet first and runs `action` once it is gone. Turn it off for a row that
    /// keeps the sheet up.
    var closesSheet = true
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
/// Picking a row closes the sheet and then runs its `action`, once the sheet is gone, so an action that presents
/// another sheet is never dropped by the one going away. The caller needs no code to close it. While the sheet is
/// locked (`isDismissLocked`) the rows ignore taps.
struct Auth0BottomSheetOptions: View {
    let options: [Auth0BottomSheetOption]

    @Environment(\.auth0Theme) private var theme
    @Environment(\.auth0BottomSheetIsLocked) private var isLocked
    @Environment(\.auth0BottomSheetDismiss) private var dismiss
    /// The icon's column grows with the text, as the symbol does.
    @ScaledMetric(relativeTo: .body) private var iconScale: CGFloat = 1

    init(_ options: [Auth0BottomSheetOption]) {
        self.options = options
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.element.id) { index, option in
                row(option)
                if index < options.count - 1 {
                    Divider().overlay(theme.colors.border.subtle)
                }
            }
        }
    }

    private func pick(_ option: Auth0BottomSheetOption) {
        if option.closesSheet { dismiss(then: option.action) } else { option.action() }
    }

    private func row(_ option: Auth0BottomSheetOption) -> some View {
        let isUsable = option.isEnabled && !isLocked
        return Button { pick(option) } label: {
            HStack(spacing: theme.spacing.md) {
                Image(systemName: option.systemImage)
                    .imageScale(.large)
                    .foregroundStyle(theme.colors.text.bold)
                    .frame(width: theme.sizes.iconMedium * iconScale)
                    .accessibilityHidden(true)
                    .opacity(isUsable ? 1 : Auth0ControlOpacity.disabled)
                VStack(alignment: .leading, spacing: theme.spacing.xxs) {
                    option.title
                        .auth0TextStyle(theme.typography.label)
                        .foregroundStyle(theme.colors.text.bold)
                        .opacity(isUsable ? 1 : Auth0ControlOpacity.disabled)
                    if let subtitle = option.subtitle {
                        subtitle
                            .auth0TextStyle(theme.typography.helper)
                            .foregroundStyle(theme.colors.text.regular)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, theme.spacing.sm)
            .frame(minHeight: theme.sizes.tapTarget)
            .contentShape(Rectangle())
            .bottomSheetHoverEffect(RoundedRectangle(cornerRadius: theme.radius.medium, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!isUsable)
    }
}
