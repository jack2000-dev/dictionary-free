import SwiftUI

struct PicturesView: View {
    private static let service = PhotoService()

    let word: String
    let allowsPhoto: Bool

    @State private var result: PhotoResult?
    @State private var image: UIImage?
    @State private var isLoading = false

    var body: some View {
        SectionHeading("Pictures")
        if allowsPhoto {
            wikipediaPhoto
        }
        Link("Find pictures on Google", destination: googleURL)
            .frame(minHeight: 44)
    }

    @ViewBuilder private var wikipediaPhoto: some View {
        switch result {
        case nil where isLoading:
            ProgressView()
                .frame(minHeight: 44)
        case nil:
            loadButton("Show photo from Wikipedia")
        case .photo(let photo):
            if let image {
                PhotoView(image: Image(uiImage: image), photo: photo, word: word)
            }
        case .some(.none):
            Text("No photo found")
                .foregroundStyle(.secondary)
        case .failed:
            loadButton("No connection. Try again.")
        }
    }

    private func loadButton(_ title: String) -> some View {
        Button(title) {
            result = nil
            isLoading = true
            Task {
                var found = await Self.service.photo(for: word)
                if case .photo(let photo) = found {
                    // Not AsyncImage, because its session accepts cookies.
                    image = await Self.service.imageData(for: photo).flatMap(UIImage.init)
                    if image == nil { found = .failed }
                }
                result = found
                isLoading = false
            }
        }
        .frame(minHeight: 44)
    }

    private var googleURL: URL {
        // Stricter than `URLComponents`, which leaves "+" as it is.
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        let query = word.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
        return URL(string: "https://www.google.com/search?tbm=isch&q=\(query)")!
    }
}

private struct PhotoView: View {
    let image: Image
    let photo: WikiPhoto
    let word: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            image
                .resizable()
                .scaledToFit()
                .frame(maxHeight: 360)
                .accessibilityLabel("Photo of \(word) from Wikipedia")
            Group {
                Text("Author: \(photo.author ?? "see photo source")")
                if let url = photo.licenseURL {
                    Link("Licence: \(photo.license)", destination: url)
                } else {
                    Text("Licence: \(photo.license)")
                }
                Link("Photo source", destination: photo.sourceURL)
                Link("Wikipedia page", destination: photo.pageURL)
            }
            .font(.footnote)
        }
    }
}
