import SwiftUI
import UIKit
import WtrgtCore
import WtrgtKit

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(RecognitionLanguagePolicy.settingKey) private var recognitionLanguage = RecognitionLanguagePolicy.automaticValue
    @State private var entries: [DiagnosticsEntry] = []
    @State private var shareItem: ShareFile?
    @State private var pendingExportURL: URL?
    @State private var errorMessage: String?

    private var supportedLanguages: [Locale.Language] {
        RecognitionLanguagePolicy.supportedLanguages
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Recognition language", selection: $recognitionLanguage) {
                        Text("Automatic").tag(RecognitionLanguagePolicy.automaticValue)
                        ForEach(supportedLanguages, id: \.maximalIdentifier) { language in
                            Text(RecognitionLanguagePolicy.displayName(for: language))
                                .tag(language.maximalIdentifier)
                        }
                    }
                    .accessibilityIdentifier(A11y.recognitionLanguagePicker)
                    LabeledContent("Using", value: RecognitionLanguagePolicy.summary)
                } header: {
                    Text("Recognition")
                } footer: {
                    Text("Automatic uses this device's preferred languages that Vision can read and lets the accurate pass detect the language. A finished scan can be re-read from its detail screen after changing this setting.")
                }

                Section {
                    LabeledContent("Saved payloads", value: "\(entries.count)")
                    if let latest = entries.first {
                        LabeledContent("Latest", value: latest.receivedAt.formatted(date: .abbreviated, time: .shortened))
                    }
                    Button("Export diagnostics", systemImage: "square.and.arrow.up") {
                        exportDiagnostics()
                    }
                    .disabled(entries.isEmpty)
                    .accessibilityIdentifier(A11y.exportDiagnostics)
                    if !entries.isEmpty {
                        Button("Clear diagnostics", systemImage: "trash", role: .destructive) {
                            DiagnosticsCenter.shared.clear()
                            refresh()
                        }
                    }
                } header: {
                    Text("Diagnostics")
                } footer: {
                    Text("MetricKit metrics and diagnostics stay on this device as JSON files. Nothing is uploaded automatically; Export shares the file only when you choose.")
                }

                Section {
                    Button("Send feedback", systemImage: "envelope") {
                        shareItem = ShareFile(text: DiagnosticsCenter.shared.feedbackText)
                    }
                    .accessibilityIdentifier(A11y.sendFeedback)
                    LabeledContent("Version", value: versionLabel)
                } header: {
                    Text("About")
                } footer: {
                    Text("Send feedback opens the share sheet with the app version, build, iOS version, and device model filled in.")
                }
            }
            .accessibilityIdentifier(A11y.settings)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier(A11y.settingsDone)
                }
            }
            .sheet(item: $shareItem, onDismiss: cleanupExport) { item in
                ActivityShare(items: [item.shareValue])
            }
            .alert("Could not export diagnostics", isPresented: errorPresented) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
            .task { refresh() }
        }
        .presentationSizing(.form)
    }

    private var versionLabel: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "unknown"
        let build = info["CFBundleVersion"] as? String ?? "unknown"
        return "\(version) (\(build))"
    }

    private var errorPresented: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )
    }

    private func refresh() {
        entries = DiagnosticsCenter.shared.entries
    }

    private func exportDiagnostics() {
        do {
            let url = try DiagnosticsCenter.shared.exportFile()
            pendingExportURL = url
            shareItem = ShareFile(url: url)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func cleanupExport() {
        guard let url = pendingExportURL else { return }
        pendingExportURL = nil
        TemporaryRecordingCleanup.removeTemporaryExport(url)
    }
}
