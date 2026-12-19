import SwiftUI

/// One card of a bean's details, shared by Add Bean and Bean edit so the two
/// forms can't drift. Each form lists the cards in its own documented order
/// (`addOrder`, `editOrder`; DESIGN.md §3.3).
struct BeanFormCard: View {
    enum Kind: Hashable {
        case identity, dates, singleOrigin, roast, process, tastingTags, notes
    }

    /// Add Bean: Identity, Dates, Single Origin, Roast Level, Process,
    /// Tasting Notes, Notes.
    static let addOrder: [Kind] = [.identity, .dates, .singleOrigin, .roast, .process, .tastingTags, .notes]
    /// Bean edit: Identity, Single Origin, Process, Roast Level, Tasting
    /// Notes, Dates, Notes.
    static let editOrder: [Kind] = [.identity, .singleOrigin, .process, .roast, .tastingTags, .dates, .notes]

    let kind: Kind
    @Binding var draft: BeanFormDraft
    var topPad: CGFloat = 0
    @Environment(\.psPalette) private var palette

    var body: some View {
        switch kind {
        case .identity: identity
        case .dates: dates
        case .singleOrigin: singleOrigin
        case .roast: roast
        case .process: process
        case .tastingTags: tastingTags
        case .notes: notes
        }
    }

    private var identity: some View {
        PSSection("Identity", topPad: topPad) {
            PSCard {
                VStack(spacing: 0) {
                    PSField(label: "Bean Name") {
                        PSTextInput(text: $draft.name, placeholder: "Black Gold")
                    }
                    PSField(label: "Roaster", last: true) {
                        PSTextInput(text: $draft.roaster, placeholder: "Onyx Coffee Lab")
                    }
                }
            }
        }
    }

    private var dates: some View {
        PSSection("Dates", topPad: topPad) {
            PSCard {
                VStack(spacing: 0) {
                    PSField(label: "Roast Date") { datePicker("Roast Date", $draft.roastDate) }
                    PSField(label: "Purchase Date", last: true) { datePicker("Purchase Date", $draft.purchaseDate) }
                }
            }
        }
    }

    private func datePicker(_ label: String, _ date: Binding<Date>) -> some View {
        DatePicker(label, selection: date, displayedComponents: .date)
            .datePickerStyle(.compact)
            .labelsHidden()
            .accentColor(palette.accent)
    }

    private var singleOrigin: some View {
        PSSection("Single Origin", topPad: topPad) {
            PSCard {
                HStack {
                    Text("Single Origin")
                        .font(PSFont.body(13))
                        .foregroundStyle(palette.inkSoft)
                    Spacer()
                    PSToggle(isOn: $draft.singleOrigin, label: "Single Origin")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
        }
    }

    private var roast: some View {
        PSSection("Roast Level", topPad: topPad) {
            PSCard {
                HStack(spacing: 6) {
                    ForEach(Roast.allCases) { r in
                        PSPill(label: r.rawValue, active: draft.roast == r, horizontalPadding: 8, verticalPadding: 9,
                               action: { draft.roast = r })
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
        }
    }

    /// Process pills; Other reveals a "Specify process" row in the same card.
    private var process: some View {
        PSSection("Process", topPad: topPad) {
            PSCard {
                VStack(alignment: .leading, spacing: 0) {
                    PSFlowLayout(spacing: 6, lineSpacing: 8) {
                        ForEach(BeanProcess.allCases) { p in
                            PSPill(
                                label: p.rawValue,
                                active: draft.process == p,
                                horizontalPadding: 12,
                                verticalPadding: 10,
                                action: {
                                    withAnimation(.easeInOut(duration: 0.2)) { draft.process = p }
                                }
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)

                    if draft.process == .other {
                        Rectangle()
                            .fill(palette.line)
                            .frame(height: 0.5)
                        PSField(label: "Specify process", last: true) {
                            PSTextInput(text: $draft.processOther, placeholder: "e.g. Anaerobic")
                        }
                    }
                }
            }
        }
    }

    private var tastingTags: some View {
        PSSection("Tasting Notes", topPad: topPad) {
            PSCard {
                PSFlowLayout(spacing: 6, alignment: .leading) {
                    ForEach(TastingTag.allCases) { tag in
                        PSPill(
                            label: tag.label,
                            active: draft.tastingTags.contains(tag),
                            action: {
                                if draft.tastingTags.contains(tag) {
                                    draft.tastingTags.remove(tag)
                                } else {
                                    draft.tastingTags.insert(tag)
                                }
                            }
                        )
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
        }
    }

    /// Its own editor rather than `PSNotesEditor`, for the bag-specific
    /// placeholder.
    private var notes: some View {
        PSSection("Notes", topPad: topPad) {
            PSCard {
                ZStack(alignment: .topLeading) {
                    if draft.notes.isEmpty {
                        Text("Tasting notes from the bag…")
                            .font(PSFont.body(13.5))
                            .foregroundStyle(palette.inkMuted)
                            .padding(.horizontal, 4)
                            .padding(.top, 8)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                    TextEditor(text: $draft.notes)
                        .font(PSFont.body(13.5))
                        .foregroundStyle(palette.ink)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 70)
                        .accessibilityLabel("Notes")
                }
                .padding(8)
            }
        }
    }
}
