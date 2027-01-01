#if DEBUG
import SwiftUI

/// Every drawing that the database uses, in pages that fit one screenshot each.
struct ContactSheet: View {
    private static let pageSize = 60

    let store: DictionaryStore

    @State private var drawings: [String] = []
    @State private var start = 0

    var body: some View {
        VStack {
            if drawings.isEmpty {
                ProgressView()
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 6), spacing: 6) {
                    ForEach(drawings.dropFirst(start).prefix(Self.pageSize), id: \.self, content: cell)
                }
                Spacer()
                Text("\(start + 1)–\(min(start + Self.pageSize, drawings.count)) of \(drawings.count)")
                    .accessibilityIdentifier("contactSheetRange")
                if start + Self.pageSize < drawings.count {
                    Button("Next") { start += Self.pageSize }
                }
            }
        }
        .padding(.horizontal, 8)
        .task { drawings = await Self.allDrawings(in: store) }
    }

    private func cell(_ asset: String) -> some View {
        VStack(spacing: 1) {
            if UIImage(named: asset) == nil {
                Text("missing").foregroundStyle(.red).frame(height: 44)
            } else {
                Image(asset).resizable().scaledToFit().frame(height: 44)
            }
            Text(asset.replacing("emoji_", with: ""))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .font(.system(size: 9))
    }

    private static func allDrawings(in store: DictionaryStore) async -> [String] {
        var drawings: Set<String> = []
        // IDs are contiguous from 0; the first missing one is the end.
        for id in 0... {
            guard let entry = try? await store.entry(id: id) else { break }
            if let drawing = entry.drawing { drawings.insert(drawing) }
        }
        return drawings.sorted()
    }
}
#endif
