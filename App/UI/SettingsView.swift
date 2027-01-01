import SwiftUI

enum Appearance: String, CaseIterable {
    case system, light, dark

    var title: String { rawValue.capitalized }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    @MainActor func applyToWindows() {
        let style: UIUserInterfaceStyle = switch self {
        case .system: .unspecified
        case .light: .light
        case .dark: .dark
        }
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            scene.windows.forEach { $0.overrideUserInterfaceStyle = style }
        }
    }
}

struct SettingsView: View {
    @Environment(UserLibrary.self) private var library
    @AppStorage("appearance") private var appearance = Appearance.system
    @State private var confirmsClear = false

    var body: some View {
        List {
            Section {
                Picker("Appearance", selection: $appearance) {
                    ForEach(Appearance.allCases, id: \.self) { Text($0.title) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } header: {
                ListHeading("Appearance")
            }
            Section {
                Button("Clear history", role: .destructive) { confirmsClear = true }
                    .disabled(library.history.isEmpty)
                    .confirmationDialog("Clear all recent words?", isPresented: $confirmsClear, titleVisibility: .visible) {
                        Button("Clear history", role: .destructive) { library.clearHistory() }
                    }
            } header: {
                ListHeading("History")
            }
            Section {
                NavigationLink("About & Sources", value: Route.about)
                    .accessibilityIdentifier("aboutButton")
            } header: {
                ListHeading("About")
            }
        }
        .listStyle(.plain)
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
    }
}
