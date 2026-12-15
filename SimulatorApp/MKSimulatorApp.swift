import SwiftUI

@main
struct MKSimulatorApp: App {
    var body: some Scene {
        WindowGroup {
            SimulatorWebView()
                .ignoresSafeArea()
                .preferredColorScheme(.dark)
                .statusBarHidden(true)
        }
    }
}
