import SwiftUI

@main
struct DictionaryFreeApp: App {
    @AppStorage("appearance") private var appearance = Appearance.system
    private let services = try? DictionaryServices()
    private let library = UserLibrary()

    init() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-resetLibrary") {
            library.saved.forEach(library.removeSaved)
            library.clearHistory()
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            content
                .environment(library)
                .preferredColorScheme(appearance.colorScheme)
                // `preferredColorScheme(nil)` alone can keep the previous scheme until the next launch.
                .onChange(of: appearance) { appearance.applyToWindows() }
        }
    }

    @ViewBuilder private var content: some View {
        if let services {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-contactSheet") {
                ContactSheet(store: services.store)
            } else {
                HomeView(services: services)
            }
            #else
            HomeView(services: services)
            #endif
        } else {
            Text(DictionaryServices.openFailure)
                .multilineTextAlignment(.center)
                .padding()
        }
    }
}

/// The two connections to the bundled database.
struct DictionaryServices {
    static let openFailure = "Dictionary data could not be opened. Please reinstall the app."

    let store: DictionaryStore
    let speller: SpellSuggester

    init() throws {
        guard let url = Bundle.main.url(forResource: "dictionary", withExtension: "sqlite") else {
            throw CocoaError(.fileNoSuchFile)
        }
        store = try DictionaryStore(url: url)
        speller = try SpellSuggester(url: url)
    }
}
