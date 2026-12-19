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
                OnbCombobox(label: "Name",
                            text: $machine.name,
                            placeholder: "Search or type a model…",
                            options: machineNames,
                            onSelect: { picked in
                                if let brand = HardwareCatalog.brand(forName: picked, kind: .machine) {
                                    machine.brand = brand
                                }
                            })
                OnbField(label: "Brand", text: $machine.brand, placeholder: "e.g. Flair Espresso")
            }

            Rectangle().fill(palette.line).frame(height: 1)
            }

            if methods.contains(.pourOver) {
            VStack(alignment: .leading, spacing: 12) {
                PSSectionLabel("Pour Over Brewer")
                OnbCombobox(label: "Name",
                            text: $brewer.name,
                            placeholder: "Search or type a dripper…",
                            options: brewerNames,
                            onSelect: { picked in
                                if let brand = HardwareCatalog.brand(forName: picked, kind: .brewer) {
                                    brewer.brand = brand
                                }
                            })
                OnbField(label: "Brand", text: $brewer.brand, placeholder: "e.g. Fellow")
            }

            Rectangle().fill(palette.line).frame(height: 1)
            }

            VStack(alignment: .leading, spacing: 12) {
                PSSectionLabel("Grinder")
                OnbCombobox(label: "Name",
                            text: $grinder.name,
                            placeholder: "Search or type a model…",
                            options: grinderNames,
                            onSelect: { picked in
                                if let brand = HardwareCatalog.brand(forName: picked, kind: .grinder) {
                                    grinder.brand = brand
                                }
                            })
                OnbField(label: "Brand", text: $grinder.brand, placeholder: "e.g. 1Zpresso")
            }
        }
    }
}

struct OnbField: View {
    let label: String
    @Binding var text: String
    var placeholder: String = ""
    @Environment(\.psPalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            PSSectionLabel(label)
            TextField(placeholder, text: $text)
                .font(PSFont.body(15, weight: .medium))
                .foregroundStyle(palette.ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(palette.card, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(palette.lineStrong, lineWidth: 1)
                )
        }
    }
}

/// Combo input that combines a free-text field with a filtered suggestions
/// dropdown. The user can pick a known model from `HardwareCatalog` or type a
/// fully custom name; selecting a suggestion fires `onSelect` so the caller
/// can auto-fill a related field (e.g. Brand).
struct OnbCombobox: View {
    let label: String
    @Binding var text: String
    var placeholder: String = ""
    let options: [String]
    var onSelect: ((String) -> Void)? = nil

    @Environment(\.psPalette) private var palette
    @State private var open = false
    /// Set when a suggestion is tapped so the resulting `text` change does not
    /// re-open the list that the tap just closed.
    @State private var suppressReopen = false
    @FocusState private var focused: Bool

    private var filtered: [String] {
        guard !text.isEmpty else { return options }
        return options.filter { $0.lowercased().contains(text.lowercased()) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            PSSectionLabel(label)
            ZStack(alignment: .trailing) {
                TextField(placeholder, text: $text)
                    .font(PSFont.body(15, weight: .medium))
                    .foregroundStyle(palette.ink)
                    .focused($focused)
                    .padding(.horizontal, 12)
                    .padding(.trailing, 36)
                    .padding(.vertical, 11)
                    .background(palette.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(open ? palette.accent : palette.lineStrong, lineWidth: 1)
                    )
                    .onChange(of: focused) { _, new in
                        if new { open = true }
                    }
                    .onChange(of: text) { _, _ in
                        if suppressReopen {
                            suppressReopen = false
                        } else {
                            open = true
                        }
                    }

                Button {
                    open.toggle()
                    if open { focused = true }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.inkSoft)
                        .rotationEffect(open ? .degrees(180) : .degrees(0))
                        .padding(.horizontal, 12)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(open ? "Hide suggestions" : "Show suggestions")
            }

            if open {
                VStack(spacing: 0) {
                    if filtered.isEmpty {
                        Text("No matches — keep typing to add a custom name.")
                            .font(PSFont.body(13))
                            .foregroundStyle(palette.inkMuted)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        ScrollView {
                            VStack(spacing: 0) {
                                ForEach(filtered, id: \.self) { opt in
                                    let active = opt == text
                                    Button {
                                        suppressReopen = text != opt
                                        text = opt
                                        onSelect?(opt)
                                        open = false
                                        focused = false
                                    } label: {
                                        HStack {
                                            Text(opt)
                                                .font(PSFont.body(14, weight: active ? .semibold : .medium))
                                                .foregroundStyle(active ? palette.accentDeep : palette.ink)
                                            Spacer()
                                            if active {
                                                Image(systemName: "checkmark")
                                                    .font(.system(size: 11, weight: .bold))
                                                    .foregroundStyle(palette.accent)
                                                    .accessibilityHidden(true)
                                            }
                                        }
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 10)
                                        .background(active ? palette.accentSoft : Color.clear)
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityAddTraits(active ? .isSelected : [])
                                }
                            }
                            .padding(4)
                        }
                        .scrollIndicators(.hidden)
                        .frame(maxHeight: 196)
                    }
                }
                .background(palette.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(palette.lineStrong, lineWidth: 0.5)
                )
                .psShadow(strong: true)
            }
        }
    }
}
