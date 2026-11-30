import SwiftUI
import WtrgtKit

extension View {
    @ViewBuilder
    func wtrgtGlassButton(prominent: Bool) -> some View {
        if #available(iOS 26.1, *) {
            if prominent {
                self.buttonStyle(.glassProminent)
            } else {
                self.buttonStyle(.glass)
            }
        } else {
            if prominent {
                self.buttonStyle(.borderedProminent)
            } else {
                self.buttonStyle(.bordered)
            }
        }
    }

    func wtrgtGlassPanel() -> some View {
        glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

struct Wordmark: View {
    var body: some View {
        Text("wtrgt")
            .font(.system(.title2, design: .rounded, weight: .semibold))
            .accessibilityIdentifier(A11y.wordmark)
            .accessibilityLabel("wtrgt")
    }
}
