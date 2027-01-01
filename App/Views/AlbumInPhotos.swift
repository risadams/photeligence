import Albums
import SwiftUI

/// An album that's already in Photos.
struct AlbumInPhotos: View {
    var id: String
    var open: (String) -> Void
    var margin: CGFloat = 40
    var smallest: CGFloat = 150
    @Environment(LibraryModel.self) private var library
    @State private var photos: [String] = []
    @State private var picking = Picking()
    /// What's been done to the tags of the photos that were picked.
    @State private var steps: [TagStep] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let album {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: 20) { title(album); facts(album) }
                        VStack(alignment: .leading, spacing: 0) {
                            title(album)
                            HStack(alignment: .firstTextBaseline, spacing: 20) { facts(album) }
                        }
                    }
                    AskedFor(album: id)
                    if album.isExtras { Text("The duplicates you don't need. \(LibraryModel.Settled.howToDelete)").foregroundStyle(Color.inkSoft).frame(maxWidth: 560, alignment: .leading) }
                    if let more = library.proposals.first(where: { $0.addsTo?.album == id }) {
                        Button("\(more.sure.count.formatted()) new to look over") { open(more.id) }.buttonStyle(.quiet)
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: smallest, maximum: 240), spacing: 6)], spacing: 6) {
                        ForEach(photos, id: \.self) { photo in
                            PhotoButton(id: photo, line: photos, points: 240, shape: 4 / 3, corner: 6, picking: $picking).accessibilityIdentifier("album photo")
                        }
                    }
                } else {
                    Text("This album isn't in Photos any more.").foregroundStyle(Color.inkMute)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(EdgeInsets(top: 0, leading: margin, bottom: 44, trailing: margin))
        }
        .picks($picking, from: photos, steps: $steps, margin: margin)
        .task(id: album) {
            photos = await Task.detached { [id] in PhotoLibrary.photos(inAlbum: id) }.value
            picking.keep(only: photos)
        }
    }

    private func title(_ album: LibraryModel.Made) -> some View { Text(album.title).font(.display).accessibilityAddTraits(.isHeader) }

    @ViewBuilder private func facts(_ album: LibraryModel.Made) -> some View {
        Text("\(album.count.formatted()) photo\(album.count == 1 ? "" : "s"), in Photos").font(.small).foregroundStyle(Color.inkMute)
        if !photos.isEmpty {
            // Its room is kept, or the photos would jump.
            Button("Select") { picking.start() }.buttonStyle(.quiet).opacity(picking.isOn ? 0 : 1).disabled(picking.isOn).accessibilityHidden(picking.isOn).accessibilityIdentifier("select")
        }
    }

    private var album: LibraryModel.Made? { library.made.first { $0.id == id } }
}
