import SwiftUI
import SwiftData

/// Top-level scene content. Decides between onboarding and the main tab UI
/// based on `AppSettings.hasCompletedOnboarding`, and applies the user's
/// chosen `preferredColorScheme`. Triggers `SettingsRow.installIfNeeded` on
/// appear so the singleton settings row exists, and shows `storeNotice`
/// (`LogbookStore`) once when the store didn't open normally.
struct RootView: View {
    var storeNotice: LogbookNotice? = nil

    @Environment(\.modelContext) private var context
    @Query private var settingsQuery: [AppSettings]
    @State private var shownNotice: LogbookNotice?

    private var settings: AppSettings? { settingsQuery.first }

    var body: some View {
        Group {
            if let settings {
                if settings.hasCompletedOnboarding {
                    MainTabView(settings: settings)
                } else {
                    OnboardingFlow(settings: settings)
                }
            } else {
                Color.clear
            }
        }
        .preferredColorScheme(colorScheme)
        .task {
            SettingsRow.installIfNeeded(context: context)
            shownNotice = storeNotice
        }
        .alert(
            shownNotice?.title ?? "",
            isPresented: Binding(get: { shownNotice != nil }, set: { if !$0 { shownNotice = nil } }),
            presenting: shownNotice
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { notice in
            Text(notice.message)
        }
    }

    private var colorScheme: ColorScheme? {
        switch settings?.appearance {
        case .light: return .light
        case .dark:  return .dark
        default:     return nil
        }
    }
}
