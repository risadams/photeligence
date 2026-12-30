import Albums
import Faces
import SwiftUI

/// Everyone who turns up, with face matching's settings beside them.
struct PeopleWall: View {
    var open: (String) -> Void
    var showAlbum: (String) -> Void
    @Environment(LibraryModel.self) private var library

    var body: some View {
        if library.strangers.isEmpty, library.namedPeople.isEmpty {
            // Nobody to show yet, so the settings are the page.
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    title
                    VStack(alignment: .leading, spacing: 20) { FaceSettings(); FacePrivacy() }.frame(maxWidth: 560, alignment: .leading)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(EdgeInsets(top: 0, leading: 40, bottom: 44, trailing: 40))
            }
        } else {
            GeometryReader { space in
                let isWide = space.size.width >= 860
                let layout = isWide ? AnyLayout(HStackLayout(alignment: .top, spacing: 48)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 36))
                ScrollView {
                    VStack(alignment: .leading, spacing: 28) {
                        title
                        layout {
                            VStack(alignment: .leading, spacing: 32) {
                                if !library.strangers.isEmpty { strangers }
                                if !library.namedPeople.isEmpty { named }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            VStack(alignment: .leading, spacing: 24) { FaceSettings(); FacePrivacy() }
                                .font(.small)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(width: isWide ? 300 : nil, alignment: .leading)
                        }
                    }
                    .padding(EdgeInsets(top: 0, leading: 40, bottom: 44, trailing: 40))
                }
            }
        }
    }

    private var title: some View {
        HStack(alignment: .firstTextBaseline, spacing: 20) {
            Text("People").font(.display).accessibilityAddTraits(.isHeader)
            Text("Name someone once and they get their own album.").font(.small).foregroundStyle(Color.inkMute)
        }
    }

    private var strangers: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Waiting for a name").font(.heading).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 210, maximum: 300), spacing: 24, alignment: .top)], alignment: .leading, spacing: 28) {
                ForEach(library.strangers) { person in
                    VStack(alignment: .leading, spacing: 12) {
                        Button { open(person.id) } label: {
                            VStack(spacing: 4) {
                                if let face = person.face { FaceImage(face: face, isRound: false).frame(height: 204) }
                                HStack(spacing: 4) { ForEach(person.sure.spread(3), id: \.self) { AssetImage(id: $0, points: 100) } }.frame(height: 64)
                            }
                            .clipShape(.rect(cornerRadius: 10))
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain).help("See the photos").accessibilityLabel("See the photos")
                        NameField(person: person)
                        HStack {
                            Button("See the photos") { open(person.id) }.buttonStyle(.quiet)
                            Spacer()
                            ForgetButton(person: person, isAside: true)
                        }
                    }
                }
            }
        }
    }

    private var named: some View {
        VStack(alignment: .leading, spacing: 18) {
            if !library.strangers.isEmpty { Color.paperEdge.frame(height: 1) }
            Text("You've named").font(.heading).accessibilityAddTraits(.isHeader)
            LazyVStack(spacing: 20) {
                ForEach(library.namedPeople, id: \.proposal) { person in
                    let photos = person.added.sorted { (library.taken[$0] ?? .distantPast, $0) < (library.taken[$1] ?? .distantPast, $1) }
                    let more = library.proposals.first { $0.addsTo?.proposal == person.proposal }
                    HStack(spacing: 20) {
                        Group {
                            if let face = library.faces.face(of: person.proposal) ?? more?.face { FaceImage(face: face) } else {
                                AssetImage(id: photos.last ?? "", points: 96).clipShape(.circle)
                            }
                        }
                        .frame(width: 96, height: 96)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(person.title).font(.heading)
                            Text("\(photos.count.formatted()) photo\(photos.count == 1 ? "" : "s")").font(.count).foregroundStyle(Color.inkMute)
                            if let more {
                                Button("\(more.sure.count.formatted()) new to look over") { open(more.id) }.buttonStyle(.quiet)
                            } else if let album = person.album {
                                Button("See the album") { showAlbum(album) }.buttonStyle(.quiet)
                            }
                        }
                        .frame(width: 160, alignment: .leading)
                        HStack(spacing: 4) { ForEach(photos.spread(4), id: \.self) { AssetImage(id: $0, points: 200) } }
                            .frame(height: 96).clipShape(.rect(cornerRadius: 10)).accessibilityHidden(true)
                    }
                }
            }
        }
    }
}
