import Albums
import Faces
import PhotoReading
import SwiftUI

/// One face, cut out of its photo.
struct FaceImage: View {
    var face: Proposal.Face
    var isRound = true
    @Environment(LibraryModel.self) private var library
    @State private var image: Image?

    var body: some View {
        Color.paperDeep
            .overlay { if let image { image.resizable().scaledToFill() } }
            .clipShape(isRound ? AnyShape(.circle) : AnyShape(.rect))
            .accessibilityHidden(true)
            .task(id: face) { image = await Self.cut(face, download: library.downloads) }
    }

    private nonisolated static func cut(_ face: Proposal.Face, download: Bool) async -> Image? {
        guard let asset = PhotoLibrary.asset(face.photo), let photo = await PhotoLoader.image(asset, maxPixels: 1280, download: download).image else { return nil }
        let (width, height) = (CGFloat(photo.width), CGFloat(photo.height))
        let side = max(face.box.width * width, face.box.height * height) * 1.7
        let square = CGRect(x: face.box.midX * width - side / 2, y: face.box.midY * height - side / 2, width: side, height: side)
        guard let cut = photo.cropping(to: square.intersection(CGRect(x: 0, y: 0, width: width, height: height)).integral) else { return nil }
        return Image(decorative: cut, scale: 1)
    }
}

struct FaceProgress: View {
    @Environment(LibraryModel.self) private var library

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ProgressLine(done: library.facesDone, total: library.total, tone: .moss)
            Text("\(library.facesDone.formatted()) of \(library.total.formatted()) photos").font(.count).foregroundStyle(Color.inkMute)
        }
    }
}

/// Turning matching and name suggestions on, and how it's going.
struct FaceSettings: View {
    /// For a page that has other settings on it too.
    var isBrief = false
    @Environment(LibraryModel.self) private var library

    var body: some View {
        let faces = library.faces
        Group {
            VStack(alignment: .leading, spacing: 4) {
                Toggle("Match faces", isOn: Binding(get: { faces.isOn }, set: { on in Task { await library.matchFaces(on) } }))
                    .font(isBrief ? .text : .heading).frame(minHeight: 44).accessibilityIdentifier("match faces")
                Text(explanation(faces)).font(isBrief ? .small : .text).foregroundStyle(isBrief ? Color.inkMute : .inkSoft)
            }
            if faces.isOn {
                VStack(alignment: .leading, spacing: 8) {
                    if library.facesDone < library.total { FaceProgress() }
                    Group {
                        Text(library.facesStatus).accessibilityIdentifier("faces status")
                        if let news = library.facesNews { Text(news).accessibilityIdentifier("faces news") }
                    }
                    .font(isBrief ? .small : .text).foregroundStyle(Color.inkSoft)
                }
                .padding(.vertical, isBrief ? 6 : 0)
                VStack(alignment: .leading, spacing: 4) {
                    Toggle("Suggest names from Contacts", isOn: Binding(get: { faces.suggestsNames }, set: { on in Task { await library.suggestNames(on) } }))
                        .font(isBrief ? .text : .heading).frame(minHeight: 44).accessibilityIdentifier("suggest names")
                    Text(isBrief && faces.suggestsNames
                        ? "You still confirm each name. Contacts is never changed."
                        : faces.suggestsNames
                        ? "If a face looks like one of your contact photos, I'll suggest that name. You still confirm it, and Contacts is never changed."
                        : "Compares faces with your contact photos and suggests a name. Contacts is never changed.")
                        .font(isBrief ? .small : .text).foregroundStyle(isBrief ? Color.inkMute : .inkSoft)
                    if faces.contactAccess == .denied {
                        Text("This device doesn't let Photeligence see Contacts. You can allow it in Settings, under Privacy & Security.")
                            .font(isBrief ? .small : .text).foregroundStyle(Color.inkSoft).accessibilityIdentifier("contacts denied")
                    } else if faces.suggestsNames, faces.contactAccess == .notAsked {
                        Button("Allow Contacts on this device") { Task { await library.allowContacts() } }.buttonStyle(.quiet)
                    }
                }
            }
        }
    }

    private func explanation(_ faces: FaceModel) -> String {
        if faces.isOn {
            "Groups photos of the same person, so you name them once and get an album of them." + (isBrief ? "" : " Each device does its own matching.")
        } else if faces.hasData {
            "Paused\(library.sharing.reachesOthers ? " on all your devices" : ""), so no new faces get matched. Everything already matched stays, and matching picks up again when you turn this back on."
        } else {
            "Finds the people who turn up most and asks you who they are. It works by measuring faces, so it's off until you turn it on. Photos doesn't share its own People names with other apps."
        }
    }
}

/// What leaves the device, and how to delete what never does.
struct FacePrivacy: View {
    var isBrief = false
    @Environment(LibraryModel.self) private var library
    @State private var isAsking = false
    /// What was deleted, once it has been. Kept as it was said, because sharing can be turned on or off afterwards.
    @State private var deleted: String?

    var body: some View {
        let faces = library.faces
        Group {
            VStack(alignment: .leading, spacing: 4) {
                if !isBrief { Text("What's shared").font(.heading).accessibilityAddTraits(.isHeader) }
                Text("While sharing is on, names, albums, your other answers and these two settings sync through your iCloud. Face data never leaves the device that made it, and it's kept out of backups.")
                    .font(isBrief ? .small : .text).foregroundStyle(isBrief ? Color.inkMute : .inkSoft)
            }
            if faces.hasData || deleted != nil {
                VStack(alignment: .leading, spacing: 4) {
                    if isAsking || deleted != nil { Text("Delete face data").font(.heading).accessibilityAddTraits(.isHeader) }
                    if isAsking {
                        Text(library.sharing.reachesOthers
                            ? "Delete it from this device and the ones that share with it? This also turns face matching off. Names and albums you approved stay."
                            : "Delete it from this device? This also turns face matching off. Names and albums you approved stay. This device isn't sharing with your others, so delete it on each of them too.")
                            .foregroundStyle(Color.inkSoft).fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 20) {
                            Button("Keep it") { isAsking = false }.buttonStyle(.quiet)
                            Button("Delete") {
                                isAsking = false
                                let onOthers = library.sharing.reachesOthers
                                Task {
                                    guard await library.deleteFaceData() else { return }
                                    deleted = onOthers
                                        ? "Face data deleted here. Your other devices delete theirs when they next connect."
                                        : "Face data deleted from this device. Your other devices keep theirs until you delete it there, or until they share with this one again."
                                }
                            }
                            .buttonStyle(.primary).accessibilityIdentifier("confirm delete")
                        }
                    } else if let deleted {
                        Text(deleted).fixedSize(horizontal: false, vertical: true).foregroundStyle(Color.inkSoft).accessibilityIdentifier("deleted")
                    } else {
                        Button("Delete face data") { isAsking = true }.buttonStyle(.quiet).accessibilityIdentifier("delete faces")
                    }
                }
            }
        }
        // Once matching is on again, "deleted" is out of date.
        .onChange(of: faces.isOn) { _, on in if on { deleted = nil } }
    }
}

extension FaceModel {
    /// The clearest look at someone.
    func face(of proposal: String) -> Proposal.Face? {
        groups.filter { $0.person.proposal == proposal }.flatMap(\.sure).max { $0.face.quality < $1.face.quality }.map { .init(photo: $0.photo, box: $0.face.box) }
    }
}
