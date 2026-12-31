import Albums
import SwiftUI

/// An album that's already in Photos.
struct AlbumInPhotos: View {
    var id: String
    var open: (String) -> Void
    var margin: CGFloat = 40
    var smallest: CGFloat = 150
    @Environment(LibraryModel.self) private var library
    @Environment(Viewer.self) private var viewer
    @State private var photos: [String] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let album {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: 20) { heading(album) }
                        VStack(alignment: .leading, spacing: 4) { heading(album) }
                    }
                    AskedFor(album: id)
                    if album.isExtras { Text("The duplicates you don't need. \(LibraryModel.Settled.howToDelete)").foregroundStyle(Color.inkSoft).frame(maxWidth: 560, alignment: .leading) }
                    if let more = library.proposals.first(where: { $0.addsTo?.album == id }) {
                        Button("\(more.sure.count.formatted()) new to look over") { open(more.id) }.buttonStyle(.quiet)
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: smallest, maximum: 240), spacing: 6)], spacing: 6) {
                        ForEach(photos, id: \.self) { photo in
                            Button { viewer.open(photo, among: photos) } label: { AssetImage(id: photo, points: 240).aspectRatio(4 / 3, contentMode: .fit).clipShape(.rect(cornerRadius: 6)).contentShape(.rect) }
                                .buttonStyle(.plain)
                                .accessibilityLabel(library.taken[photo].map { "Photo from \($0.formatted(date: .long, time: .shortened))" } ?? "Photo")
                                .accessibilityIdentifier("album photo")
                        }
                    }
                } else {
                    Text("This album isn't in Photos any more.").foregroundStyle(Color.inkMute)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(EdgeInsets(top: 0, leading: margin, bottom: 44, trailing: margin))
        }
        .task(id: album) { photos = await Task.detached { [id] in PhotoLibrary.photos(inAlbum: id) }.value }
    }

    @ViewBuilder private func heading(_ album: LibraryModel.Made) -> some View {
        Text(album.title).font(.display).accessibilityAddTraits(.isHeader)
        Text("\(album.count.formatted()) photo\(album.count == 1 ? "" : "s"), in Photos").font(.small).foregroundStyle(Color.inkMute)
    }

    private var album: LibraryModel.Made? { library.made.first { $0.id == id } }
}
