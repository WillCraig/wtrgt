import SwiftUI
import WtrgtKit

struct PersistenceRecoveryView: View {
    let errorMessage: String
    let onRetry: () -> Void
    let onReset: () -> Void

    @State private var confirmReset = false

    var body: some View {
        ContentUnavailableView {
            Label("Could not open your scan library", systemImage: "externaldrive.badge.exclamationmark")
        } description: {
            VStack(spacing: 8) {
                Text("Your existing scans were not deleted. Free up storage or try opening the library again.")
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        } actions: {
            VStack(spacing: 12) {
                Button("Try again", action: onRetry)
                    .wtrgtGlassButton(prominent: true)
                    .accessibilityIdentifier(A11y.persistenceRetry)

                Button("Reset scan database", role: .destructive) {
                    confirmReset = true
                }
                .wtrgtGlassButton(prominent: false)
                .accessibilityIdentifier(A11y.persistenceReset)
            }
        }
        .padding()
        .accessibilityIdentifier(A11y.persistenceRecovery)
        .confirmationDialog(
            "Reset scan database?",
            isPresented: $confirmReset,
            titleVisibility: .visible
        ) {
            Button("Reset scan database", role: .destructive, action: onReset)
        } message: {
            Text("This removes the unreadable database files so wtrgt can create a new library. Extracted text in the broken database cannot be recovered.")
        }
    }
}
