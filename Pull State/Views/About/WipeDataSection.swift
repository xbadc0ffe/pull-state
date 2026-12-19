import SwiftUI
import SwiftData

/// About's red Wipe Data button and its outcome line. The user picks a
/// `WipeScope`, then confirms twice (a scope-specific alert with the counts,
/// then "Are you sure?"), each dialog opening once the previous one has gone.
/// Every scope wipes while the sheet is still open, so a failure is reported
/// here. A full reset then closes the sheet and switches to onboarding a
/// moment later, so the app never swaps screens under an open sheet.
struct WipeDataSection: View {
    @Bindable var settings: AppSettings
    @Environment(\.psPalette) private var palette
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var shots: [Shot]

    @State private var showChooser = false
    @State private var showConfirm = false
    @State private var showFinal = false
    /// Left set when the dialogs close (it is replaced on the next pick), so
    /// their text doesn't change while they animate out.
    @State private var scope: WipeScope? = nil
    /// The line under the button: a finished wipe, or a failed one.
    @State private var message: String?
    @State private var failed = false

    var body: some View {
        VStack(spacing: 8) {
            wipeButton
            if let message {
                Text(message)
                    .font(PSFont.body(11))
                    .foregroundStyle(failed ? palette.bad : palette.inkSoft)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
        }
        .alert(confirmTitle, isPresented: $showConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Continue", role: .destructive) {
                AboutSheet.afterAlertCloses { showFinal = true }
            }
        } message: {
            Text(confirmMessage)
        }
        // On its own view, so it can't hide the alert above.
        .background {
            Color.clear
                .alert("Are you sure?", isPresented: $showFinal) {
                    Button("Cancel", role: .cancel) {}
                    Button(scope?.confirmLabel ?? "Wipe", role: .destructive, action: wipe)
                } message: {
                    Text("This can't be undone.")
                }
        }
    }

    private var wipeButton: some View {
        Button {
            message = nil
            showChooser = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "trash")
                    .accessibilityHidden(true)
                Text("Wipe Data")
            }
            .font(PSFont.body(13, weight: .bold))
            .foregroundStyle(palette.bad)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(palette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(palette.bad.opacity(0.6), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .confirmationDialog("Wipe data", isPresented: $showChooser, titleVisibility: .visible) {
            ForEach(WipeScope.allCases) { choice in
                Button(choice.title, role: .destructive) {
                    scope = choice
                    AboutSheet.afterAlertCloses { showConfirm = true }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Choose what to delete. You'll be asked to confirm twice before anything is removed.")
        }
    }

    private var confirmTitle: String {
        switch scope {
        case .shots:      return "Delete all shots?"
        case .library:    return "Delete shots, beans & hardware?"
        case .everything: return "Reset everything?"
        case nil:         return ""
        }
    }

    private var confirmMessage: String {
        let shotCount = shots.entryCountLabel
        let beanCount = countLabel((try? context.fetchCount(FetchDescriptor<Bean>())) ?? 0, "bean")
        let hardwareCount = countLabel((try? context.fetchCount(FetchDescriptor<Equipment>())) ?? 0, "hardware item")
        let body: String
        switch scope {
        case .shots:
            body = "This permanently deletes \(shotCount) and their photos. Beans, recipes, hardware and settings stay."
        case .library:
            body = "This permanently deletes \(shotCount), \(beanCount) and \(hardwareCount), with their photos and recipes. Settings stay; bag numbers start again at #1."
        case .everything:
            body = "This permanently deletes every shot, bean, hardware item and photo, and resets all settings. Pull State starts over with onboarding."
        case nil:
            return ""
        }
        return body + " Export your shots first if you want a copy."
    }

    /// Runs after the second confirmation.
    private func wipe() {
        guard let scope else { return }
        do {
            try DataWiper.wipe(scope, in: context, settings: settings, deferOnboarding: scope == .everything)
        } catch {
            failed = true
            message = "Couldn't wipe your data. Please try again."
            return
        }
        guard scope == .everything else {
            failed = false
            message = scope.doneMessage
            return
        }
        let context = context
        let settings = settings
        dismiss()
        AboutSheet.afterAlertCloses {
            DataWiper.returnToOnboarding(settings: settings, in: context)
        }
    }

    private func countLabel(_ n: Int, _ noun: String) -> String {
        "\(n) \(noun)\(n == 1 ? "" : "s")"
    }
}
