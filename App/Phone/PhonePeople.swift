#if os(iOS)
import Albums
import SwiftUI

/// People waiting for a name, and people who have one.
struct PhonePeople: View {
    var open: (String) -> Void
    var showAlbum: (String) -> Void
    var name: (String) -> Void
    var settings: () -> Void
    @Environment(LibraryModel.self) private var library

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PhoneHeader(title: "People", note: "Name someone once and they get their own album.", prefersFaces: true, settings: settings)
                Group {
                    if library.strangers.isEmpty, library.namedPeople.isEmpty {
                        // Nobody to show yet, so the settings are the page.
                        VStack(alignment: .leading, spacing: 20) { FaceSettings(); FacePrivacy() }.padding(.top, 6)
                    } else {
                        if !library.strangers.isEmpty { waiting }
                        if !library.namedPeople.isEmpty { named }
                    }
                }
                .padding(.horizontal, 20)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.bottom, 24)
        }
        .fadesAtTheTop()
    }

    private var waiting: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Waiting for a name").font(.heading).accessibilityAddTraits(.isHeader).padding(.bottom, 8)
            ForEach(library.strangers) { person in
                Button { name(person.id) } label: {
                    VStack(spacing: 0) {
                        HStack(spacing: 3) {
                            FaceImage(face: person.face ?? .init(photo: "", box: .zero), isRound: false).frame(width: 96)
                            ForEach(person.sure.spread(3), id: \.self) { AssetImage(id: $0, points: 110) }
                        }
                        .frame(height: 96)
                        .clipShape(.rect(cornerRadius: 10))
                        HStack {
                            Text("Who's this?").font(.custom("Fraunces", size: 18, relativeTo: .headline).italic()).foregroundStyle(Color.rose)
                            Spacer()
                            Text("in \(person.sure.count.formatted()) photos").font(.count).foregroundStyle(Color.inkMute)
                        }
                        .frame(minHeight: 40)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("stranger")
            }
        }
    }

    private var named: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("You've named").font(.heading).accessibilityAddTraits(.isHeader)
            ForEach(library.namedPeople, id: \.proposal) { person in
                let more = library.proposals.first { $0.addsTo?.proposal == person.proposal }
                HStack(spacing: 14) {
                    Button { if let album = person.album { showAlbum(album) } } label: {
                        Group {
                            if let face = library.faces.face(of: person.proposal) ?? more?.face { FaceImage(face: face) } else {
                                AssetImage(id: person.added.min() ?? "", points: 64).clipShape(.circle)
                            }
                        }
                        .frame(width: 64, height: 64)
                    }
                    .buttonStyle(.plain).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 0) {
                        Button { if let album = person.album { showAlbum(album) } } label: {
                            HStack(alignment: .firstTextBaseline) {
                                Text(person.title).font(.heading)
                                Spacer()
                                Text("\(person.added.count.formatted()) photo\(person.added.count == 1 ? "" : "s")").font(.count).foregroundStyle(Color.inkMute)
                            }
                            .frame(minHeight: more == nil ? 64 : 32).contentShape(.rect)
                        }
                        .buttonStyle(.plain).accessibilityIdentifier("named")
                        if let more { Button("\(more.sure.count.formatted()) new to look over") { open(more.id) }.buttonStyle(.quiet) }
                    }
                }
            }
        }
    }
}

/// The albums they've said yes to.
struct PhoneAlbums: View {
    var show: (String) -> Void
    var settings: () -> Void
    @Environment(LibraryModel.self) private var library
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                PhoneHeader(title: "In Photos", note: "The albums you've said yes to.", settings: settings)
                if library.made.isEmpty {
                    Text(library.hasLooked ? "None yet. Say yes to a proposal and its album shows up here, and in Photos." : "Looking through your library").foregroundStyle(Color.inkMute).padding(.horizontal, 20)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: textSize.isAccessibilitySize ? 260 : 150, maximum: 400), spacing: 14, alignment: .top)], alignment: .leading, spacing: 22) {
                    ForEach(library.made) { album in
                        Button { show(album.id) } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                AssetImage(id: album.cover ?? "", points: 200).frame(height: 150).clipShape(.rect(cornerRadius: 10))
                                VStack(alignment: .leading, spacing: 0) {
                                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                                        Text(album.title).font(.custom("Fraunces", size: 18, relativeTo: .headline).weight(.medium)).multilineTextAlignment(.leading)
                                        Spacer(minLength: 0)
                                        Text(album.count.formatted()).font(.count).foregroundStyle(Color.inkMute)
                                    }
                                    if let more = library.proposals.first(where: { $0.addsTo?.album == album.id }) {
                                        Text("\(more.sure.count.formatted()) new to look over").font(.small.italic()).foregroundStyle(Color.rose)
                                    }
                                }
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("album")
                    }
                }
                .padding(.horizontal, 20)
            }
            .padding(.bottom, 24)
        }
        .fadesAtTheTop()
    }
}
#endif
