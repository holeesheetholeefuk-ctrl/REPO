import SwiftUI
import WebKit

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var cleared = false

    private var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Website") {
                    Button("Open in Safari") { UIApplication.shared.open(AppConfig.baseURL) }
                    Button("Clear cache & cookies", role: .destructive) { clearData() }
                }
                Section("About") {
                    LabeledContent("App", value: AppConfig.appName)
                    LabeledContent("Version", value: version)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .alert("Cleared", isPresented: $cleared) {
                Button("OK") {}
            } message: {
                Text("Website data was removed. You may need to sign in again.")
            }
        }
        .tint(AppConfig.accent)
        .dynamicTypeSize(.small)
        .preferredColorScheme(AppConfig.forceDarkMode ? .dark : nil)
        .presentationDetents([.medium, .large])
    }

    private func clearData() {
        Task {
            await WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(),
                                                          modifiedSince: .distantPast)
            cleared = true
        }
    }
}
