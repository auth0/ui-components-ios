import Combine
import SwiftUI
import Auth0UniversalComponents

/// Where a screen asks for a toast on the screen that comes next. Welcome shows it with `auth0Toast(_:)`, so a toast
/// asked for while Welcome is being pushed appears once it is on screen.
@MainActor
final class ToastCenter: ObservableObject {
    @Published var message: Auth0ToastMessage?

    func show(_ text: String) {
        message = Auth0ToastMessage(text)
    }
}
