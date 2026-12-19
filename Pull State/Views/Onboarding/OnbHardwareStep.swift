import SwiftUI

/// Onboarding hardware: "What do you brew?" (Espresso / Pour Over, at least
/// one stays on), then a machine and/or brewer for the picked methods, and a
/// grinder.
struct OnbHardwareStep: View {
    @Binding var methods: Set<BrewMethod>
    @Binding var machine: OnbHardwareEntry
    @Binding var brewer: OnbHardwareEntry
    @Binding var grinder: OnbHardwareEntry
    @Environment(\.psPalette) private var palette

    private var machineNames: [String] { HardwareCatalog.machines.map(\.name) }
    private var brewerNames: [String] { HardwareCatalog.brewers.map(\.name) }
    private var grinderNames: [String] { HardwareCatalog.grinders.map(\.name) }

    private func toggle(_ m: BrewMethod) {
        if methods.contains(m) {
            if methods.count > 1 { methods.remove(m) }
        } else {
            methods.insert(m)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 6) {
                PSDisplay("Your hardware", size: 28)
                Text("Tell Pull State what you brew with. You can add more later.")
                    .font(PSFont.body(13))
                    .foregroundStyle(palette.inkSoft)
            }
            .padding(.top, 12)

            VStack(alignment: .leading, spacing: 8) {
                PSSectionLabel("What do you brew?")
                HStack(spacing: 8) {
                    ForEach(BrewMethod.allCases) { m in
                        PSPill(
                            label: m.label,
                            active: methods.contains(m),
                            horizontalPadding: 8,
                            verticalPadding: 11,
                            fontSize: 13,
                            action: { withAnimation(.easeInOut(duration: 0.2)) { toggle(m) } }
                        )
                        .frame(maxWidth: .infinity)
                    }
                }
                Text("Pick one or both. You can switch on the Log tab any time.")
                    .font(PSFont.body(11))
                    .foregroundStyle(palette.inkMuted)
            }

            if methods.contains(.espresso) {
            VStack(alignment: .leading, spacing: 12) {
                PSSectionLabel("Espresso Machine")
                PSCombobox(label: "Name",
                            text: $machine.name,
                            placeholder: "Search or type a model…",
                            options: machineNames,
                            onSelect: { picked in
                                if let brand = HardwareCatalog.brand(forName: picked, kind: .machine) {
                                    machine.brand = brand
                                }
                            })
                PSLabeledField(label: "Brand", text: $machine.brand, placeholder: "e.g. Flair Espresso")
            }

            Rectangle().fill(palette.line).frame(height: 1)
            }

            if methods.contains(.pourOver) {
            VStack(alignment: .leading, spacing: 12) {
                PSSectionLabel("Pour Over Brewer")
                PSCombobox(label: "Name",
                            text: $brewer.name,
                            placeholder: "Search or type a dripper…",
                            options: brewerNames,
                            onSelect: { picked in
                                if let brand = HardwareCatalog.brand(forName: picked, kind: .brewer) {
                                    brewer.brand = brand
                                }
                            })
                PSLabeledField(label: "Brand", text: $brewer.brand, placeholder: "e.g. Fellow")
            }

            Rectangle().fill(palette.line).frame(height: 1)
            }

            VStack(alignment: .leading, spacing: 12) {
                PSSectionLabel("Grinder")
                PSCombobox(label: "Name",
                            text: $grinder.name,
                            placeholder: "Search or type a model…",
                            options: grinderNames,
                            onSelect: { picked in
                                if let brand = HardwareCatalog.brand(forName: picked, kind: .grinder) {
                                    grinder.brand = brand
                                }
                            })
                PSLabeledField(label: "Brand", text: $grinder.brand, placeholder: "e.g. 1Zpresso")
            }
        }
    }
}
