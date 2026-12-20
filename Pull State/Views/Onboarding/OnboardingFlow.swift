import SwiftUI
import SwiftData

/// Four-step onboarding: Welcome → Hardware → Bean → Ready. The Hardware step
/// asks what the user brews (espresso, pour over or both) and offers a
/// machine and/or brewer to match, plus a grinder. Finishing (and "Skip
/// setup", the same path) saves the setup by `OnboardingSetup`'s rules and
/// flips `hasCompletedOnboarding`; the user lands on the Log tab.
struct OnboardingFlow: View {
    @Bindable var settings: AppSettings
    @Environment(\.modelContext) private var context
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var step: OnboardingStep = .welcome
    @State private var setup = OnboardingSetup()
    @State private var saveFailed = false

    private var palette: PSPalette { PSPalette.resolve(for: scheme, typeSize: typeSize) }

    var body: some View {
        ZStack {
            PSPageBackground()
            VStack(spacing: 0) {
                // Progress dots
                HStack(spacing: 6) {
                    ForEach(OnboardingStep.allCases, id: \.self) { i in
                        Capsule()
                            .fill(i.rawValue <= step.rawValue ? palette.accent : palette.lineStrong)
                            .frame(width: i == step ? 22 : 6, height: 6)
                            .animation(.easeInOut(duration: 0.25), value: step)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 14)
                .padding(.bottom, 8)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Step \(step.rawValue + 1) of \(OnboardingStep.allCases.count)")

                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        switch step {
                        case .welcome:
                            OnbWelcomeStep(
                                appearance: Binding(
                                    get: { settings.appearance },
                                    set: { settings.appearance = $0; context.saveQuietly() }
                                ),
                                temperatureUnit: Binding(
                                    get: { settings.temperatureUnit },
                                    set: { settings.temperatureUnit = $0; context.saveQuietly() }
                                )
                            )
                        case .hardware:
                            OnbHardwareStep(methods: $setup.methods, machine: $setup.machine,
                                            brewer: $setup.brewer, grinder: $setup.grinder)
                        case .bean:
                            OnbBeanStep(bean: $setup.bean, bagNumber: settings.nextBagNumber)
                        case .ready:
                            OnbReadyStep(setup: setup)
                        }
                    }
                    .padding(.horizontal, 22)
                    .padding(.vertical, 8)
                }
                .scrollIndicators(.hidden)

                VStack(spacing: 10) {
                    Button {
                        if let next = step.next {
                            withAnimation(.easeOut(duration: 0.18)) { step = next }
                        } else {
                            finish()
                        }
                    } label: {
                        Text(continueLabel)
                            .font(PSFont.body(15, weight: .bold))
                            .tracking(0.4)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(palette.accent, in: RoundedRectangle(cornerRadius: PSRadius.card, style: .continuous))
                            .psShadow(strong: true)
                    }
                    .buttonStyle(.plain)

                    HStack {
                        if let previous = step.previous {
                            Button {
                                withAnimation(.easeOut(duration: 0.18)) { step = previous }
                            } label: {
                                Text("‹ Back")
                                    .font(PSFont.body(15, weight: .medium))
                                    .foregroundStyle(palette.inkSoft)
                            }
                            .buttonStyle(.plain)
                        } else {
                            Spacer().frame(height: 1)
                        }
                        Spacer()
                        Button(action: finish) {
                            Text("Skip setup")
                                .font(PSFont.body(15, weight: .medium))
                                .foregroundStyle(palette.inkMuted)
                                .underline()
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 10)
                .padding(.bottom, 28)
            }
            .psContentColumn()
        }
        .environment(\.psPalette, palette)
        .psSaveFailedAlert(isPresented: $saveFailed)
    }

    private var continueLabel: String {
        switch step {
        case .welcome: return "BEGIN SETUP"
        case .hardware, .bean: return "CONTINUE"
        case .ready: return setup.methods.contains(.espresso) ? "PULL YOUR FIRST SHOT" : "LOG YOUR FIRST BREW"
        }
    }

    private func finish() {
        // A failure discards everything and keeps onboarding on screen.
        if !setup.finish(settings: settings, in: context) { saveFailed = true }
    }
}

/// The onboarding pages, in order.
enum OnboardingStep: Int, CaseIterable {
    case welcome, hardware, bean, ready

    var next: OnboardingStep? { OnboardingStep(rawValue: rawValue + 1) }
    var previous: OnboardingStep? { OnboardingStep(rawValue: rawValue - 1) }
}

/// Everything onboarding collects, and the one rule for saving it, apart
/// from the view so it is unit-tested. Names, brands and the roaster are
/// trimmed. A machine is saved only for espresso and a brewer only for pour
/// over; any piece of hardware or bean only with a name (a brand alone is
/// dropped). A saved bean takes the next bag number, so the counter moves
/// only then. Log opens on espresso unless only pour over was picked.
struct OnboardingSetup {
    var methods: Set<BrewMethod> = [.espresso]
    var machine = OnbHardwareEntry()
    var brewer = OnbHardwareEntry()
    var grinder = OnbHardwareEntry()
    var bean = OnbBeanEntry()

    /// What will be saved, trimmed; nil for nothing. The Ready page shows
    /// exactly these.
    var savedMachine: OnbHardwareEntry? { methods.contains(.espresso) ? machine.trimmed : nil }
    var savedBrewer: OnbHardwareEntry? { methods.contains(.pourOver) ? brewer.trimmed : nil }
    var savedGrinder: OnbHardwareEntry? { grinder.trimmed }
    var savedBean: OnbBeanEntry? { bean.trimmed }

    /// The Log tab's method once onboarding is done.
    var logMethod: BrewMethod { methods.contains(.espresso) ? .espresso : .pourOver }

    /// Inserts what will be saved, sets the Log method, marks onboarding
    /// done and saves. False when the save failed: every change is rolled
    /// back, the bag number included, and onboarding stays open. Once
    /// onboarding is done it does nothing, so a second tap of the finish
    /// button can't save everything twice.
    @discardableResult
    func finish(settings: AppSettings, in context: ModelContext) -> Bool {
        guard !settings.hasCompletedOnboarding else { return true }
        if let m = savedMachine { context.insert(Equipment(name: m.name, brand: m.brand, kind: .machine)) }
        if let g = savedGrinder { context.insert(Equipment(name: g.name, brand: g.brand, kind: .grinder)) }
        if let b = savedBrewer { context.insert(Equipment(name: b.name, brand: b.brand, kind: .brewer)) }
        settings.logMethod = logMethod
        if let b = savedBean {
            context.insert(Bean(
                name: b.name,
                bagNumber: settings.takeNextBagNumber(),
                roaster: b.roaster,
                singleOrigin: true,
                process: .washed,
                roast: b.roast
            ))
        }
        settings.hasCompletedOnboarding = true
        return context.saveOrRollBack()
    }
}

/// A machine, brewer or grinder as typed on the Hardware page.
struct OnbHardwareEntry {
    var name = ""
    var brand = ""

    /// Name and brand trimmed; nil without a name.
    var trimmed: OnbHardwareEntry? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        return OnbHardwareEntry(name: name, brand: brand.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}

/// The bean as typed on the Bean page.
struct OnbBeanEntry {
    var name = ""
    var roaster = ""
    var roast: Roast = .medium

    /// Name and roaster trimmed; nil without a name.
    var trimmed: OnbBeanEntry? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        return OnbBeanEntry(name: name, roaster: roaster.trimmingCharacters(in: .whitespacesAndNewlines), roast: roast)
    }
}
