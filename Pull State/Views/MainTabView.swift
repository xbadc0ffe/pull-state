import SwiftUI
import SwiftData

/// App shell. Owns the single `NavigationStack`, the four-tab switcher, the
/// Log tab's Espresso / Pour Over menu, and every modal sheet (About, Add
/// Bean, Add Hardware). Pushes `\.psPalette` and `\.psTempUnit` into the
/// environment for the whole tree, including every sheet (sheets do not
/// inherit environment automatically).
///
/// All four tab screens stay mounted for the life of the shell and are shown
/// or hidden with opacity. A `switch` would destroy the inactive screen and
/// with it every `@State` it owns (scroll positions, History's selection,
/// sheets in flight). Keeping them alive costs four live `@Query`s, which is
/// negligible at this app's data size.
///
/// The method menu (`LogMethodMenu`) opens from a double tap or long press
/// on LOG, sits just above that tab item (found through `LogTabAnchorKey`),
/// and closes on a pick or a tap anywhere else. A pick stores
/// `AppSettings.logMethod` and shows the Log tab.
struct MainTabView: View {
    @Bindable var settings: AppSettings
    @Environment(\.modelContext) private var context
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var selected: PSTab = .log
    @State private var navPath = NavigationPath()
    @State private var showAbout: Bool = false
    @State private var showAddBean: Bool = false
    @State private var addHardwareKind: EquipmentKind? = nil
    @State private var showLogMenu = false

    private var palette: PSPalette { PSPalette.resolve(for: scheme, typeSize: typeSize) }

    var body: some View {
        NavigationStack(path: $navPath) {
            ZStack {
                PSPageBackground()

                VStack(spacing: 0) {
                    ZStack {
                        pane(.log) {
                            LogScreen(onShowAbout: { showAbout = true })
                        }
                        pane(.history) {
                            HistoryScreen(onShowAbout: { showAbout = true })
                        }
                        pane(.beans) {
                            BeansScreen(
                                onAdd: { showAddBean = true },
                                onShowAbout: { showAbout = true }
                            )
                        }
                        pane(.hardware) {
                            HardwareScreen(
                                onAdd: { kind in addHardwareKind = kind },
                                onShowAbout: { showAbout = true }
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    PSTabBar(
                        selected: $selected,
                        logMethod: settings.logMethod,
                        onOpenLogMenu: { showLogMenu = true },
                        onPickLogMethod: pickLogMethod
                    )
                    .psContentColumn()
                }
            }
            .overlayPreferenceValue(LogTabAnchorKey.self) { anchor in
                logMenuLayer(anchor: anchor)
            }
            .sensoryFeedback(.selection, trigger: showLogMenu) { _, open in open }
            .sensoryFeedback(.selection, trigger: settings.logMethod)
            .navigationDestination(for: NavRoute.self) { route in
                Group {
                    switch route {
                    case .shot(let id):
                        ShotDetailView(shotID: id)
                    case .bean(let id):
                        BeanDetailView(beanID: id)
                    case .hardware(let id):
                        HardwareDetailView(hardwareID: id)
                    }
                }
                .toolbar(.hidden, for: .navigationBar)
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .environment(\.psPalette, palette)
        .environment(\.psTempUnit, settings.temperatureUnit)
        .sheet(isPresented: $showAbout) {
            AboutSheet(settings: settings)
                .environment(\.psPalette, palette)
                .environment(\.psTempUnit, settings.temperatureUnit)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationBackground(palette.surface)
        }
        .sheet(isPresented: $showAddBean) {
            BeanAddForm(settings: settings, onCancel: { showAddBean = false }, onSaved: { _ in showAddBean = false })
                .environment(\.psPalette, palette)
                .environment(\.psTempUnit, settings.temperatureUnit)
                .presentationBackground(palette.page)
        }
        .sheet(item: $addHardwareKind) { kind in
            HardwareAddForm(kind: kind, onCancel: { addHardwareKind = nil }, onSaved: { _ in addHardwareKind = nil })
                .environment(\.psPalette, palette)
                .environment(\.psTempUnit, settings.temperatureUnit)
                .presentationBackground(palette.page)
        }
    }

    /// The open method menu over a clear layer that closes it on any tap.
    /// The menu's bottom-left corner sits 8 pt above the tab bar's top-left
    /// corner (the LOG item is inset 5 pt inside the bar).
    @ViewBuilder
    private func logMenuLayer(anchor: Anchor<CGRect>?) -> some View {
        GeometryReader { proxy in
            if showLogMenu, let anchor {
                let item = proxy[anchor]
                ZStack {
                    Color.clear
                        .contentShape(Rectangle())
                        .ignoresSafeArea()
                        .onTapGesture { closeLogMenu() }
                        .accessibilityHidden(true)
                    // The frame pins the menu's bottom edge (its `.top`
                    // guide here) to y = 0; the offset then lifts it into place.
                    LogMethodMenu(
                        current: settings.logMethod,
                        onPick: pickLogMethod,
                        onDismiss: closeLogMenu
                    )
                    .alignmentGuide(.top) { $0[.bottom] }
                    .offset(x: item.minX - Self.logMenuInset, y: item.minY - Self.logMenuInset - Self.logMenuGap)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.15), value: showLogMenu)
    }

    /// The LOG item's inset inside the tab bar, and the gap above the bar.
    private static let logMenuInset: CGFloat = 5
    private static let logMenuGap: CGFloat = 8

    private func pickLogMethod(_ method: BrewMethod) {
        if settings.logMethod != method {
            settings.logMethod = method
            try? context.save()
        }
        withAnimation(.easeOut(duration: 0.18)) { selected = .log }
        closeLogMenu()
    }

    private func closeLogMenu() {
        showLogMenu = false
    }

    /// One always-mounted tab surface. Inactive panes are invisible, ignore
    /// touches, and are hidden from VoiceOver so only the selected tab reads.
    @ViewBuilder
    private func pane<Content: View>(_ tab: PSTab, @ViewBuilder content: () -> Content) -> some View {
        let active = selected == tab
        content()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .opacity(active ? 1 : 0)
            .allowsHitTesting(active)
            .accessibilityHidden(!active)
            .zIndex(active ? 1 : 0)
    }
}

/// Destinations pushable on the shared `NavigationStack`. Each case carries the
/// `PersistentIdentifier` of the SwiftData model the detail view will load.
enum NavRoute: Hashable {
    case shot(PersistentIdentifier)
    case bean(PersistentIdentifier)
    case hardware(PersistentIdentifier)
}
