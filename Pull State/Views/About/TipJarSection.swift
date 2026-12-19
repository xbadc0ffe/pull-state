import SwiftUI
import SwiftData

/// About's tip jar: the "Buy me a coffee!" button, Restore Purchases and the
/// restore outcome line. The app-wide `StoreManager` (from the environment)
/// owns the StoreKit state; this section asks it for the product only while
/// About is open, and mirrors its `tipEntitled` into `AppSettings.hasTipped`
/// both ways, so a re-installed user keeps the "tipped" state without
/// re-purchasing and a refund clears it. Nothing in the app is gated on it.
struct TipJarSection: View {
    @Bindable var settings: AppSettings
    @Environment(\.psPalette) private var palette
    @Environment(\.modelContext) private var context
    @Environment(StoreManager.self) private var store
    @State private var restoreMessage: String?
    @State private var restoreFailed = false

    var body: some View {
        VStack(spacing: 0) {
            tipButton
                .padding(.top, 18)
            restoreButton
                .padding(.top, 10)
            if let restoreMessage {
                Text(restoreMessage)
                    .font(PSFont.body(11))
                    .foregroundStyle(restoreFailed ? palette.bad : palette.inkSoft)
                    .multilineTextAlignment(.center)
                    .padding(.top, 8)
            }
        }
        .task {
            // The product load can stall offline, so the tipped state is
            // brought up to date first.
            setTipped(await store.hasPriorEntitlement())
            await store.loadProductIfNeeded()
        }
        .onChange(of: store.tipEntitled) { _, entitled in
            setTipped(entitled)
        }
    }

    private var tipButton: some View {
        Button {
            Task {
                if await store.purchase() {
                    setTipped(true)
                }
            }
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(settings.hasTipped
                              ? AnyShapeStyle(palette.accent)
                              : AnyShapeStyle(LinearGradient(colors: [palette.accent, palette.accentDeep],
                                                             startPoint: .topLeading, endPoint: .bottomTrailing)))
                        .frame(width: 42, height: 42)
                    if settings.hasTipped {
                        Image(systemName: "checkmark")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(.white)
                    } else {
                        Image(systemName: "cup.and.saucer.fill")
                            .font(.system(size: 18))
                            .foregroundStyle(.white)
                    }
                }
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(settings.hasTipped ? "Thanks for the coffee!" : "Buy me a coffee!")
                        .font(PSFont.body(14.5, weight: .bold))
                        .foregroundStyle(palette.ink)
                    Text(tipSubtitle)
                        .font(PSFont.body(12))
                        .foregroundStyle(palette.inkSoft)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                if !settings.hasTipped, let price = store.displayPrice {
                    Text(price)
                        .font(PSFont.mono(13, weight: .bold))
                        .tracking(0.3)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(palette.accent, in: Capsule())
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(settings.hasTipped ? palette.accentSoft : palette.card,
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(settings.hasTipped ? palette.accent : palette.lineStrong, lineWidth: 1)
            )
            .psShadow(strong: !settings.hasTipped)
        }
        .buttonStyle(.plain)
        .disabled(settings.hasTipped || store.purchaseInFlight || store.product == nil)
    }

    private var restoreButton: some View {
        Button {
            Task {
                restoreMessage = nil
                switch await store.restore() {
                case .restored:
                    setTipped(true)
                    restoreFailed = false
                    restoreMessage = "Purchase restored. Thanks for the coffee!"
                case .nothingToRestore:
                    restoreFailed = false
                    restoreMessage = "No previous purchase found."
                case .failed:
                    restoreFailed = true
                    restoreMessage = "Couldn't restore purchases. Try again later."
                case .cancelled:
                    break
                }
            }
        } label: {
            Text(store.restoreInFlight ? "Restoring…" : "Restore Purchases")
                .font(PSFont.body(13, weight: .bold))
                .foregroundStyle(palette.accent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(palette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(palette.lineStrong, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .disabled(store.restoreInFlight || store.purchaseInFlight)
    }

    private var tipSubtitle: String {
        if settings.hasTipped { return "Means the world. Now back to dialing in." }
        if store.product == nil { return "The tip jar isn't available right now." }
        return "Support development with a one-time tip."
    }

    /// Copies the tip's entitlement into the `hasTipped` cache, either way.
    private func setTipped(_ tipped: Bool) {
        guard settings.hasTipped != tipped else { return }
        settings.hasTipped = tipped
        context.saveQuietly()
    }
}
