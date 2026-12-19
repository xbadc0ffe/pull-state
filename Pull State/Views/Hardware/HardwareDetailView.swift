import SwiftUI
import SwiftData

/// Hardware detail screen — read mode shows photo, name, brand, live shot
/// count, and date added. Edit mode allows name / brand / photo changes.
/// Delete uses the `.nullify` rule so historical shots survive the deletion.
struct HardwareDetailView: View {
    let hardwareID: PersistentIdentifier
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.psPalette) private var palette

    @Query private var equipment: [Equipment]
    private var item: Equipment? { equipment.first }

    @State private var editing = false
    @State private var showDeleteConfirm = false
    @State private var saveFailed = false

    @State private var dName: String = ""
    @State private var dBrand: String = ""
    @State private var dPhotoData: Data? = nil

    init(hardwareID: PersistentIdentifier) {
        self.hardwareID = hardwareID
        let id = hardwareID
        _equipment = Query(filter: #Predicate<Equipment> { $0.persistentModelID == id })
    }

    var body: some View {
        ZStack {
            PSPageBackground()
            VStack(spacing: 0) {
                PSNavBar(title: editing ? "Edit \(item?.kind.singular.lowercased() ?? "item")" : (item?.kind.singular ?? "Hardware")) {
                    if editing {
                        PSNavTextButton(title: "Cancel", muted: true) { editing = false }
                    } else {
                        PSNavBackButton { dismiss() }
                    }
                } trailing: {
                    if let item {
                        if editing {
                            PSNavSaveButton {
                                if commit(into: item) { editing = false } else { saveFailed = true }
                            }
                        } else {
                            PSNavTextButton(title: "Edit", weight: .semibold) {
                                load(from: item)
                                editing = true
                            }
                        }
                    }
                }
                .psContentColumn()

                if let item {
                    contentBody(for: item)
                } else {
                    Text("Hardware not found")
                        .foregroundStyle(palette.inkSoft)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .alert("Delete \(item?.name ?? "this item")?", isPresented: $showDeleteConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                if let item {
                    context.delete(item)
                    if context.saveOrRollBack() { dismiss() } else { saveFailed = true }
                }
            }
        } message: {
            Text("Past \(item?.countNoun ?? "shot")s logged with this \(item?.kind.singular.lowercased() ?? "item") will stay in your history but will no longer reference it.")
        }
        .psSaveFailedAlert(isPresented: $saveFailed)
    }

    @ViewBuilder
    private func contentBody(for item: Equipment) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                photoView(for: item)

                if editing {
                    editFields(for: item)
                } else {
                    viewFields(for: item)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 30)
            .psContentColumn()
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder
    private func photoView(for item: Equipment) -> some View {
        if editing {
            PSEditablePhotoHeader(data: $dPhotoData, label: item.kind.singular.uppercased())
        } else {
            PSPhotoThumb(data: item.photo, label: item.kind.singular.uppercased(), radius: 14, hero: true)
                .frame(maxWidth: .infinity)
                .aspectRatio(1, contentMode: .fit)
        }
    }

    @ViewBuilder
    private func viewFields(for item: Equipment) -> some View {
        HStack(alignment: .firstTextBaseline) {
            PSDisplay(item.name, size: 26)
            Spacer()
        }
        Text(item.brand.isEmpty ? "—" : item.brand)
            .font(PSFont.body(13))
            .foregroundStyle(palette.inkSoft)

        PSSection("Stats") {
            PSCard {
                VStack(spacing: 0) {
                    PSField(label: item.kind == .machine ? "Shots pulled" : "\(item.countNoun.capitalized)s logged") {
                        PSValueText(text: "\(item.shotCount)", fontSize: 13.5)
                    }
                    PSField(label: "Date added", last: true) {
                        PSValueText(text: PSFmt.shortDate(item.createdAt), fontSize: 13)
                    }
                }
            }
        }

        Button(role: .destructive) {
            showDeleteConfirm = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "trash")
                Text("Delete \(item.kind.singular.lowercased())")
                    .font(PSFont.body(14, weight: .bold))
                    .tracking(0.4)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(palette.bad, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .psShadow(strong: true)
        }
        .buttonStyle(.plain)
        .padding(.top, 6)
    }

    @ViewBuilder
    private func editFields(for item: Equipment) -> some View {
        PSSection("Identity") {
            PSCard {
                VStack(spacing: 0) {
                    PSField(label: "Name") {
                        PSTextInput(text: $dName, placeholder: item.kind.examplePlaceholder, alignment: .trailing)
                    }
                    PSField(label: "Brand", last: true) {
                        PSTextInput(text: $dBrand, placeholder: item.kind.exampleBrandPlaceholder, alignment: .trailing)
                    }
                }
            }
        }
    }

    private func load(from item: Equipment) {
        dName = item.name
        dBrand = item.brand
        dPhotoData = item.photoData
    }

    /// Writes the edit into `item` and saves; false when the save failed
    /// (nothing changed, the edit stays open).
    private func commit(into item: Equipment) -> Bool {
        item.name = dName.isEmpty ? item.kind.defaultName : dName
        item.brand = dBrand
        item.photoData = dPhotoData
        return context.saveOrRollBack()
    }
}
