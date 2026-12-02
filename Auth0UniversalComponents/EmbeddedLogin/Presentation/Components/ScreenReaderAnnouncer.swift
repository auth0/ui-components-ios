import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Has the platform's screen reader say something, without moving its focus. The one place sign-in and sign-up post
/// announcements, so every platform gets them (VoiceOver on iOS, macOS and visionOS).
enum ScreenReaderAnnouncer {

    /// `queued` waits behind what is being said (the heading it just moved to) instead of cutting it off. Only UIKit
    /// can ask for that; AppKit posts at a medium priority, which is queued the same way.
    @MainActor
    static func announce(_ text: String, queued: Bool = false) {
        #if canImport(UIKit)
        if queued {
            let spoken = NSAttributedString(string: text, attributes: [.accessibilitySpeechQueueAnnouncement: true])
            UIAccessibility.post(notification: .announcement, argument: spoken)
        } else {
            UIAccessibility.post(notification: .announcement, argument: text)
        }
        #elseif canImport(AppKit)
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: text,
                                        .priority: NSAccessibilityPriorityLevel.medium.rawValue])
        #endif
    }
}
