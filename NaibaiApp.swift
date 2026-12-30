import SwiftUI

@main
struct NaibaiApp: App {
    @StateObject private var store = AppStore()
    @StateObject private var searcher = SearchViewModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(searcher)
                .preferredColorScheme(.dark)
                .tint(Color(red: 0.31, green: 0.52, blue: 0.86))
        }
    }
}
