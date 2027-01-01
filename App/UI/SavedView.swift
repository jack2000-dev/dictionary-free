import SwiftUI

struct SavedView: View {
    @Environment(UserLibrary.self) private var library

    var body: some View {
        List {
            ForEach(library.saved, id: \.self) { word in
                NavigationLink(word, value: Route.name(word))
                    .accessibilityIdentifier("saved-\(word)")
            }
            .onDelete { offsets in
                offsets.map { library.saved[$0] }.forEach(library.removeSaved)
            }
        }
        .listStyle(.plain)
        .overlay {
            if library.saved.isEmpty {
                Text("Words you save appear here.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding()
            }
        }
        .navigationTitle("Saved")
        .navigationBarTitleDisplayMode(.inline)
    }
}
