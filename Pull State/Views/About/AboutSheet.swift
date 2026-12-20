import SwiftUI
import SwiftData

/// About sheet presented from any tab's "…" icon: the header (logo, name,
/// version), the settings card (Built by / Website / Contact / GitHub /
/// Temperature / Appearance / Recipe Suggestions, then `ExportShotsRow`),
/// `WipeDataSection`, `TipJarSection` and a footer tagline. Website, Contact
/// and GitHub are `Link`s (Safari, Mail).
struct AboutSheet: View {
    @Bindable var settings: AppSettings
    @Environment(\.psPalette) private var palette
    @Environment(\.dismiss) private var dismiss
    @Environment(StoreManager.self) private var store
    @Environment(\.modelContext) private var context

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    PSNavCloseButton { dismiss() }
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)

                header
                    .padding(.top, 20)
                    .padding(.bottom, 8)

                settingsCard
                    .padding(.horizontal, 18)
                    .padding(.top, 10)

                WipeDataSection(settings: settings)
                    .padding(.horizontal, 18)
                    .padding(.top, 10)

                TipJarSection(settings: settings)
                    .padding(.horizontal, 18)

                Text("A precision logbook for your espresso practice.\nMade for people who care about pulls.")
                    .font(PSFont.body(12))
                    .foregroundStyle(palette.inkSoft)
                    .multilineTextAlignment(.center)
                    .padding(14)
                    .background(palette.surfaceAlt, in: RoundedRectangle(cornerRadius: PSRadius.panel, style: .continuous))
                    .padding(.horizontal, 18)
                    .padding(.top, 18)

                if let err = store.purchaseError {
                    Text(err)
                        .font(PSFont.body(11))
                        .foregroundStyle(palette.bad)
                        .padding(.top, 10)
                        .padding(.horizontal, 18)
                }

                Spacer(minLength: 24)
            }
            .psContentColumn()
        }
        .scrollIndicators(.hidden)
        .background(palette.surface)
    }

    private var header: some View {
        VStack(spacing: 10) {
            // Decorative: the title below names the app.
            Image(decorative: "badc0ffe-logo")
                .resizable()
                .scaledToFit()
                .frame(maxWidth: 160)
                .padding(.vertical, 6)
            PSDisplay("Pull State", size: 26)
            if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
                Text("v \(version)")
                    .font(PSFont.mono(11))
                    .tracking(1)
                    .foregroundStyle(palette.inkMuted)
            }
        }
    }

    private var settingsCard: some View {
        PSCard {
            VStack(spacing: 0) {
                PSField(label: "Built by") {
                    PSValueText(text: "badc0ffe", fontSize: 13)
                }
                PSField(label: "Website") {
                    linkValue("badc0ffe.net", to: "https://badc0ffe.net")
                }
                PSField(label: "Contact") {
                    linkValue("info@badc0ffe.net", to: "mailto:info@badc0ffe.net")
                }
                PSField(label: "GitHub") {
                    linkValue("github.com/xbadc0ffe/pull-state", to: "https://github.com/xbadc0ffe/pull-state")
                }
                PSField(label: "Temperature") {
                    PSSegmentedSwitch(options: TemperatureUnit.allCases, selection: saving(\.temperatureUnit),
                                      title: \.pickerLabel)
                }
                PSField(label: "Appearance") {
                    PSSegmentedSwitch(options: AppearanceMode.allCases, selection: saving(\.appearance),
                                      title: \.label)
                }
                PSField(label: "Recipe Suggestions") {
                    PSToggle(isOn: saving(\.autoRecipePromptEnabled), label: "Recipe Suggestions")
                }
                ExportShotsRow(unit: settings.temperatureUnit)
            }
        }
    }

    /// A binding to one setting that saves as soon as it changes, so a
    /// later failed save elsewhere, which rolls back everything unsaved,
    /// can't undo it.
    private func saving<Value>(_ setting: ReferenceWritableKeyPath<AppSettings, Value>) -> Binding<Value> {
        Binding(
            get: { settings[keyPath: setting] },
            set: {
                settings[keyPath: setting] = $0
                context.saveQuietly()
            }
        )
    }

    /// Accent, underlined row value that opens `address` (Safari, Mail).
    @ViewBuilder
    private func linkValue(_ text: String, to address: String) -> some View {
        if let url = URL(string: address) {
            Link(destination: url) {
                Text(text)
                    .font(PSFont.mono(13, weight: .semibold))
                    .foregroundStyle(palette.accent)
                    .underline()
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
            }
        }
    }

    /// Runs `show` (the next dialog, or the share sheet) once the alert that
    /// called it has finished animating away; presenting at once can be
    /// dropped. One delay for every hand-off in About.
    static func afterAlertCloses(_ show: @escaping () -> Void) {
        Task {
            try? await Task.sleep(for: EntrySaver.alertSpacing)
            show()
        }
    }
}

extension Collection<Shot> {
    /// "12 shots", "6 brews" or "12 shots and 3 brews", for About's export
    /// and wipe copy.
    var entryCountLabel: String {
        let brews = filter { $0.method == .pourOver }.count
        return BrewMethod.entryCounts(shots: count - brews, brews: brews)
    }
}
