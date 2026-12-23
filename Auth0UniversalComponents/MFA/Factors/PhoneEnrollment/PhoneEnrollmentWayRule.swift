import Foundation

/// Whether the user is asked how the code reaches their phone, and which way is first. Pure: no UI, no network.
///
/// The server lists the ways it can reach a phone (text, call). The user is asked only when there is a choice.
enum PhoneEnrollmentWayRule {
    /// Ask only when the server lists two or more ways. One way (a voice-only or a text-only phone) is used without
    /// asking; none means there is nothing to send.
    static func asks(_ offered: [PhoneEnrollmentWay]) -> Bool {
        Set(offered).count >= 2
    }

    /// The way that is selected first, and the one used when nothing is asked: text when it is listed, otherwise
    /// whatever the server listed first.
    ///
    /// A list with no way at all can't reach here (the adapter makes no offer without one). Text is returned anyway,
    /// the way every earlier version sent, so a call is never made that nobody asked for.
    static func initial(_ offered: [PhoneEnrollmentWay]) -> PhoneEnrollmentWay {
        offered.contains(.text) ? .text : offered.first ?? .text
    }
}

/// How an offer carries the ways the server listed, so the adapter can say them and the factor can read them without
/// either knowing the other's types: one comma-separated entry in the offer's `info`.
extension PhoneEnrollmentWay {
    private static let offerKey = "ways"

    /// The `info` of an offer that lists `ways`.
    static func offerInfo(for ways: [PhoneEnrollmentWay]) -> [String: String] {
        [offerKey: ways.map(\.rawValue).joined(separator: ",")]
    }

    /// The ways `offer` lists, once each, text before voice. An offer that lists none (one made before ways were
    /// carried, or with a way this version doesn't know) is a text, as it always was.
    static func listed(in offer: MfaFactorOffer) -> [PhoneEnrollmentWay] {
        let names = Set((offer.info[offerKey] ?? "").split(separator: ",").map(String.init))
        let ways = allCases.filter { names.contains($0.rawValue) }
        return ways.isEmpty ? [.text] : ways
    }
}
