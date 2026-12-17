import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// Two small reads of the platform the sheet needs and SwiftUI doesn't give: how tall the window is, and whether the
// keyboard that came up is for a field in this sheet.

extension View {
    /// Reports the height of the window this view is in, not this view's own: a sheet is sized against the screen it
    /// comes up over, wherever it is attached. On macOS a window can be taller than the screen, so it reports the
    /// height of the screen the window is on, without the menu bar and the Dock.
    func reportsWindowHeight(_ report: @escaping (CGFloat) -> Void) -> some View {
        #if canImport(UIKit) || canImport(AppKit)
        background(WindowHeightProbe(report: report).allowsHitTesting(false).accessibilityHidden(true))
        #else
        self
        #endif
    }

    /// Reports the keyboard coming up or going away, but only for a field inside this view's own sheet: a keyboard
    /// from a sheet on top of it, or from another window, is not this sheet's.
    func reportsKeyboard(_ report: @escaping (Bool) -> Void) -> some View {
        #if canImport(UIKit)
        background(KeyboardProbe(report: report).allowsHitTesting(false).accessibilityHidden(true))
        #else
        self
        #endif
    }
}

#if canImport(UIKit)
private struct WindowHeightProbe: UIViewRepresentable {
    let report: (CGFloat) -> Void

    func makeUIView(context: Context) -> ProbeView { ProbeView() }

    func updateUIView(_ view: ProbeView, context: Context) { view.report = report }

    final class ProbeView: UIView {
        var report: ((CGFloat) -> Void)?
        /// What was last sent: a layout that changed nothing writes no state.
        private var lastHeight: CGFloat?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            send()
        }

        /// A new size, a rotation: the probe lays out again with the view it sits behind.
        override func layoutSubviews() {
            super.layoutSubviews()
            send()
        }

        private func send() {
            guard let height = window?.bounds.height, height != lastHeight else { return }
            lastHeight = height
            // Never during layout: it writes state.
            DispatchQueue.main.async { [weak self] in self?.report?(height) }
        }
    }
}

#elseif canImport(AppKit)
private struct WindowHeightProbe: NSViewRepresentable {
    let report: (CGFloat) -> Void

    func makeNSView(context: Context) -> ProbeView { ProbeView() }

    func updateNSView(_ view: ProbeView, context: Context) { view.report = report }

    final class ProbeView: NSView {
        var report: ((CGFloat) -> Void)?
        /// What was last sent: a layout that changed nothing writes no state.
        private var lastHeight: CGFloat?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            send()
        }

        /// A new size, a window moved to another screen: the probe lays out again with the view it sits behind.
        override func layout() {
            super.layout()
            send()
        }

        private func send() {
            guard let height = (window?.screen ?? NSScreen.main)?.visibleFrame.height, height != lastHeight else {
                return
            }
            lastHeight = height
            // Never during layout: it writes state.
            DispatchQueue.main.async { [weak self] in self?.report?(height) }
        }
    }
}
#endif

#if canImport(UIKit)
@MainActor
private enum FirstResponderBox {
    weak static var responder: UIResponder?
}

private extension UIResponder {
    /// Whoever has the keyboard now, found by asking the system to send an action to it.
    static func currentFirstResponder() -> UIResponder? {
        FirstResponderBox.responder = nil
        UIApplication.shared.sendAction(#selector(captureAsFirstResponder), to: nil, from: nil, for: nil)
        return FirstResponderBox.responder
    }

    @objc func captureAsFirstResponder() {
        MainActor.assumeIsolated { FirstResponderBox.responder = self }
    }
}

private struct KeyboardProbe: UIViewRepresentable {
    let report: (Bool) -> Void

    func makeUIView(context: Context) -> ProbeView { ProbeView() }

    func updateUIView(_ view: ProbeView, context: Context) { view.report = report }

    final class ProbeView: UIView {
        var report: ((Bool) -> Void)?
        private var observers: [NSObjectProtocol] = []

        override func didMoveToWindow() {
            super.didMoveToWindow()
            observers.forEach(NotificationCenter.default.removeObserver)
            observers = []
            guard window != nil else { return }
            let center = NotificationCenter.default
            observers.append(center.addObserver(forName: UIResponder.keyboardWillShowNotification, object: nil,
                                                queue: .main) { [weak self] note in
                let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect ?? .zero
                MainActor.assumeIsolated { self?.keyboardWillShow(height: frame.height) }
            })
            observers.append(center.addObserver(forName: UIResponder.keyboardWillHideNotification, object: nil,
                                                queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.report?(false) }
            })
        }

        /// A keyboard that is only a shortcut bar (an iPad with a hardware keyboard) covers nothing, so it is not one.
        private func keyboardWillShow(height: CGFloat) {
            guard BottomSheetBehavior.keyboardCoversSheet(height: height),
                  let field = UIResponder.currentFirstResponder() as? UIView, let sheet = enclosingView else { return }
            if field.isDescendant(of: sheet) { report?(true) }
        }

        /// The view of the controller that shows this sheet: a sheet on top of it is another controller's view.
        private var enclosingView: UIView? {
            var responder: UIResponder? = self
            while let next = responder?.next {
                if let controller = next as? UIViewController { return controller.view }
                responder = next
            }
            return nil
        }
    }
}
#endif
