import SwiftUI
import SwiftData

/// App entry point. Opens the SwiftData store (`LogbookStore`, with its
/// recovery rules), creates the app-wide `StoreManager`, installs the global
/// select-all-on-focus observer, and hands off to `RootView`.
@main
struct Pull_StateApp: App {
    let container: ModelContainer
    /// Set when the store didn't open normally; `RootView` shows it once so
    /// an empty or unsaved logbook isn't a mystery.
    let storeNotice: LogbookNotice?

    @State private var store = StoreManager()

    init() {
        // UI tests only (`UITestSupport`, Debug builds): an in-memory demo store.
        if let demo = UITestSupport.container() {
            container = demo
            storeNotice = nil
        } else {
            let opened = LogbookStore.open(ModelConfiguration(schema: PullStateSchema.schema))
            container = opened.container
            storeNotice = opened.notice
        }
        SelectAllOnFocus.install()
        ScrollRestFix.install()
    }

    var body: some Scene {
        WindowGroup {
            RootView(storeNotice: storeNotice)
                .environment(store)
        }
        .modelContainer(container)
    }
}
