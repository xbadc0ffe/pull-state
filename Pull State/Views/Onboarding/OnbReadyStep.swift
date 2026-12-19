import SwiftUI

/// The last onboarding page: a summary of what Finish will save
/// (`OnboardingSetup`'s saved entries), with "—" and no check for anything
/// that won't be.
struct OnbReadyStep: View {
    let setup: OnboardingSetup

    @Environment(\.psPalette) private var palette

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Circle()
                    .fill(palette.accentSoft)
                    .frame(width: 76, height: 76)
                    .overlay(Circle().strokeBorder(palette.accent, lineWidth: 1))
                Image(systemName: "checkmark")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundStyle(palette.accent)
            }
            .accessibilityHidden(true)
            .padding(.top, 22)

            PSDisplay("You're dialed.", size: 32)
                .padding(.top, 18)

            Text(setup.methods.contains(.espresso)
                 ? "Here's your setup. Time to pull your first shot."
                 : "Here's your setup. Time to brew your first pour over.")
                .font(PSFont.body(13))
                .foregroundStyle(palette.inkSoft)
                .multilineTextAlignment(.center)
                .padding(.top, 8)
                .frame(maxWidth: 260)

            VStack(alignment: .leading, spacing: 10) {
                if setup.methods.contains(.espresso) {
                    hardwareRow(label: "MACHINE", setup.savedMachine)
                }
                if setup.methods.contains(.pourOver) {
                    hardwareRow(label: "BREWER", setup.savedBrewer)
                }
                hardwareRow(label: "GRINDER", setup.savedGrinder)
                if let bean = setup.savedBean {
                    summaryRow(label: "BEAN", value: bean.name,
                               sub: "\(bean.roaster.isEmpty ? "—" : bean.roaster) · \(bean.roast.rawValue)", saved: true)
                } else {
                    summaryRow(label: "BEAN", value: "—", sub: "", saved: false)
                }
            }
            .padding(.top, 22)
            .frame(maxWidth: .infinity)
        }
    }

    private func hardwareRow(label: String, _ entry: OnbHardwareEntry?) -> some View {
        summaryRow(label: label, value: entry?.name ?? "—", sub: entry?.brand ?? "", saved: entry != nil)
    }

    @ViewBuilder
    private func summaryRow(label: String, value: String, sub: String, saved: Bool) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                PSSectionLabel(label)
                Text(value)
                    .font(PSFont.display(18, weight: .semibold))
                    .foregroundStyle(palette.ink)
                // A space keeps the line, so every row is the same height.
                Text(sub.isEmpty ? " " : sub)
                    .font(PSFont.body(11))
                    .foregroundStyle(palette.inkSoft)
            }
            Spacer()
            Image(systemName: "checkmark")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(palette.accent)
                .opacity(saved ? 1 : 0)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .psCardChrome(radius: PSRadius.panel)
    }
}
