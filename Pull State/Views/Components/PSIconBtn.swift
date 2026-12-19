import SwiftUI

/// Circular icon button used in nav bars, 48 pt (`PSNavMetrics.button`) on
/// tab screens and sub-pages alike: the standard `PSRoundButton`. `label` is
/// the VoiceOver name and is required at every call site — an SF Symbol name
/// like "ellipsis" is not an acceptable accessibility label.
struct PSIconBtn: View {
    let systemName: String
    let label: String
    var size: CGFloat = PSNavMetrics.button
    let action: () -> Void

    var body: some View {
        PSRoundButton(symbol: systemName, label: label, size: size, action: action)
    }
}
