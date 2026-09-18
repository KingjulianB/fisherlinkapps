import SwiftUI

@main
struct FisherLinkCaptureApp: App {
    @State private var isLoggedIn = false

    var body: some Scene {
        WindowGroup {
            if isLoggedIn {
                CaptureView()
            } else {
                LoginView(onLoggedIn: { isLoggedIn = true })
            }
        }
    }
}
