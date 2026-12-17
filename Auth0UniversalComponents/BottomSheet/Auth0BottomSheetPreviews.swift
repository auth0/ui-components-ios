#if DEBUG
import SwiftUI

// Previews only, and compiled into debug builds only. The sheet itself holds no words; these are sample copy for
// looking at it.

private struct SheetPreviewHost: View {
    var lines = 0
    var isLocked = false
    var size: BottomSheetSize = .adaptive
    @State private var isPresented = true
    @State private var text = ""

    private func close() { isPresented = false }

    var body: some View {
        Color.gray.opacity(0.2)
            .ignoresSafeArea()
            .auth0BottomSheet(isPresented: $isPresented, isDismissLocked: isLocked, size: size) {
                Auth0BottomSheet(title: Text("Enter your phone number"),
                                 subtitle: Text("We will send you a verification code through SMS."),
                                 closeLabel: Text("Close"), onClose: close) {
                    VStack(alignment: .leading, spacing: 8) {
                        TextField("Phone number", text: $text)
                            .textFieldStyle(.roundedBorder)
                        ForEach(0..<lines, id: \.self) { Text("Line \($0 + 1) of a long explanation").font(.body) }
                    }
                } footer: {
                    Button("Continue", action: {}).buttonStyle(.borderedProminent).frame(maxWidth: .infinity)
                }
            }
    }
}

private struct OptionsPreviewHost: View {
    @State private var isPresented = true

    var body: some View {
        Color.gray.opacity(0.2)
            .ignoresSafeArea()
            .auth0BottomSheet(isPresented: $isPresented) {
                Auth0BottomSheet(title: Text("Try another way")) {
                    Auth0BottomSheetOptions([
                        .init(id: "call", systemImage: "phone", title: Text("Call me with the code"),
                              subtitle: Text("We'll call and read you the code"), isEnabled: false, action: {}),
                        .init(id: "text", systemImage: "message", title: Text("Text me a new code"),
                              subtitle: Text("To +1415*****23"), action: {}),
                        .init(id: "number", systemImage: "pencil", title: Text("Use a different number"),
                              subtitle: Text("Go back and change your number"), action: {}),
                        .init(id: "method", systemImage: "checklist", title: Text("Choose a different method"),
                              subtitle: Text("Authenticator app or push notification"), action: {})
                    ])
                }
            }
    }
}

#Preview("Fits its content") { SheetPreviewHost() }
#Preview("Half the screen") { SheetPreviewHost(size: .half) }
#Preview("Half the screen, long content") { SheetPreviewHost(lines: 40, size: .half) }
#Preview("Two thirds of the screen") { SheetPreviewHost(size: .tall) }
#Preview("Dark") { SheetPreviewHost().preferredColorScheme(.dark) }
#Preview("Largest text") { SheetPreviewHost().environment(\.dynamicTypeSize, .accessibility5) }
#Preview("Taller than the screen") { SheetPreviewHost(lines: 40) }
#Preview("A request is running") { SheetPreviewHost(isLocked: true) }
#Preview("A list of choices, no close button") { OptionsPreviewHost() }
#Preview("A list of choices, dark") { OptionsPreviewHost().preferredColorScheme(.dark) }
#endif
