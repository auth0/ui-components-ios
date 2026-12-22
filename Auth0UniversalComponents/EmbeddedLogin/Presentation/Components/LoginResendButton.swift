import SwiftUI

/// "Resend Code", or the title it is given ("Call again"), with a cooldown that starts when it appears and after each
/// resend. The button is `CountdownResendButton`'s, as plain text; this only owns the timer.
public struct LoginResendButton: View {
    /// Disables the row while a verify is in flight.
    let isBusy: Bool
    /// Skips what's left of the countdown, e.g. when the code expired and only a new one helps.
    let isAvailableNow: Bool
    /// `nil` is "Resend Code".
    let title: String?
    let onResend: () -> Void

    /// Starts with the button, so typing in the code field (which redraws it) can't hold the countdown back.
    @State private var cooldown: ResendCooldown

    public init(cooldown: Int = 60, isBusy: Bool = false, isAvailableNow: Bool = false, title: String? = nil,
                onResend: @escaping () -> Void) {
        self.isBusy = isBusy
        self.isAvailableNow = isAvailableNow
        self.title = title
        self.onResend = onResend
        _cooldown = State(initialValue: ResendCooldown(seconds: cooldown))
    }

    public var body: some View {
        // Ticks only while there is something to count, then stops redrawing.
        TimelineView(.explicit(ResendCooldown.ticks(until: cooldown.endsAt, from: .now))) { context in
            CountdownResendButton(remaining: isAvailableNow ? 0 : cooldown.remaining(at: context.date),
                                  isBusy: isBusy, title: title.map { Auth0Text($0) } ?? Auth0Text.login.resend.button,
                                  look: .text) {
                onResend()
                cooldown.restart()
            }
        }
    }
}
