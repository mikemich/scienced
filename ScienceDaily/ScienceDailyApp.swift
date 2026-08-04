import SwiftUI

@main
struct ScienceDailyApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                #if os(macOS)
                .frame(minWidth: 720, minHeight: 560)
                #endif
        }
    }
}
