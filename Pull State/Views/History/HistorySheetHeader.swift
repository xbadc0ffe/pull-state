import SwiftUI

/// The top of History's Filter, Sort and bulk edit sheets: the title and a
/// Close button, so the three can't drift apart.
struct HistorySheetHeader: View {
    let title: String
    let onClose: () -> Void

    var body: some View {
        HStack {
            PSDisplay(title, size: 20)
            Spacer()
            PSNavTextButton(title: "Close", muted: true, action: onClose)
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 12)
        .psContentColumn()
    }
}
