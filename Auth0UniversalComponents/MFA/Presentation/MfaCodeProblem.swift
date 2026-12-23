import SwiftUI

/// What a code step says is wrong under its boxes, if anything: a lost connection, then a wrong code. Pure, so the
/// order is tested without drawing a step, and every code step (a code the user already has, the first code of a new
/// set-up) words it the same way. Each caller passes its own words.
enum MfaCodeProblem: Equatable {
    case noConnection
    case invalidCode

    /// `nil` when nothing is wrong. A rejection the user has since retyped over (`isRejectionHidden`) is no longer
    /// shown; a dropped connection stays until the next check starts, since retyping doesn't fix it. Any other error
    /// ends the step, so it is never said here.
    init?(requestError: MfaError?, isCodeRejected: Bool, isRejectionHidden: Bool) {
        if requestError == .network {
            self = .noConnection
        } else if isCodeRejected && !isRejectionHidden {
            self = .invalidCode
        } else {
            return nil
        }
    }

    func text(noConnection: String, invalidCode: String) -> String {
        switch self {
        case .noConnection: return noConnection
        case .invalidCode: return invalidCode
        }
    }
}

/// What a code of digits may hold. A paste or a hardware keyboard can bring spaces or other scripts' digits, and only
/// 0 to 9 can be sent.
enum MfaCodeDigits {
    /// `text` without anything that isn't an ASCII digit.
    static func only(_ text: String) -> String {
        String(text.filter { $0.isASCII && $0.isNumber })
    }

    /// Whether `code` is exactly `length` ASCII digits.
    static func isComplete(_ code: String, length: Int) -> Bool {
        code.count == length && code.allSatisfy { $0.isASCII && $0.isNumber }
    }
}

extension View {
    /// Keeps `isHidden` in step with what the user does: a rejected code stops showing once the user types again, and
    /// shows again when the next rejection arrives.
    func mfaTracksRejection(of code: String, isRejected: Bool, isHidden: Binding<Bool>) -> some View {
        self
            .onChangeCompat(of: code) { _ in isHidden.wrappedValue = true }
            .onChangeCompat(of: isRejected) { if $0 { isHidden.wrappedValue = false } }
    }
}
