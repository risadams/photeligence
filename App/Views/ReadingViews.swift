import Faces
import PhotoReading
import SwiftUI

extension LibraryModel {
    /// One line on how reading is going.
    var readingStatus: String {
        switch readiness {
        case .turnedOff: "Turn on Apple Intelligence to find holidays and activities"
        case .downloading: "Apple's model is still downloading"
        case .unavailable, .unsupportedDevice: "Apple's model isn't available right now"
        case .ready:
            if !hasLooked { "Looking through your library" }
            else if total > 0, done >= total { "All \(total.formatted()) photos read" }
            else if waitingForPower { "Waiting until you're charging" }
            else if isReading { "Reading your library" }
            else if !wantsReading { "Paused" }
            else { "\((total - done).formatted()) photos couldn't be read yet" }
        }
    }

    /// The same for faces.
    var facesStatus: String {
        if !faces.isOn { "Face matching is off" }
        else if !hasLooked { "Looking through your library" }
        else if total > 0, facesDone >= total { "Looked for faces in all \(total.formatted()) photos" }
        else if readiness != .ready { "Waiting for Apple's model" }
        else if waitingForPower { "Waiting until you're charging" }
        else if isReading { "Looking for faces" }
        else if !wantsReading { "Paused along with reading" }
        else { "\((total - facesDone).formatted()) photos couldn't be checked yet" }
    }

    /// What came of it so far, because the first question can take a while to turn up.
    var facesNews: String? {
        guard faces.isOn, hasLooked else { return nil }
        let waiting = proposals.count { $0.kind == .person && $0.addsTo == nil }
        if waiting > 0 { return waiting == 1 ? "Someone is waiting for a name in your proposals." : "\(waiting) people are waiting for a name in your proposals." }
        guard namedPeople.isEmpty else { return nil }
        let most = faces.groups.map(\.sure.count).max() ?? 0
        if facesDone >= total { return "Nobody is in \(People.fewestPhotos) photos or more, so there's no one to ask about." }
        return "I'll ask who someone is once they're in \(People.fewestPhotos) photos." + (most > 1 && most < People.fewestPhotos ? " The closest so far is in \(most)." : "")
    }
}

struct ProgressLine: View {
    var done: Int
    var total: Int
    var tone = Color.teal

    var body: some View {
        GeometryReader { space in
            ZStack(alignment: .leading) {
                Color.paperEdge
                tone.frame(width: total == 0 ? 0 : space.size.width * Double(done) / Double(total))
            }
            .clipShape(.capsule)
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}

#if os(macOS)
struct ReadingView: View {
    @Environment(LibraryModel.self) private var library

    var body: some View {
        @Bindable var library = library
        Page {
            Text(library.isReading ? "this takes a while" : "taking a break").font(.hand).foregroundStyle(Color.teal)
            Text("Reading your library").font(.display)
            VStack(alignment: .leading, spacing: 8) {
                ProgressLine(done: library.done, total: library.total)
                HStack {
                    Text("\(library.done.formatted()) of \(library.total.formatted()) photos").font(.count).foregroundStyle(Color.inkMute)
                    Spacer()
                    if library.readiness == .ready, library.done < library.total || library.facesDone < library.total {
                        Button(library.wantsReading ? "Pause" : "Resume") { library.wantsReading.toggle() }
                            .buttonStyle(.quiet).accessibilityIdentifier("pause")
                    }
                }
                Text(library.readingStatus).foregroundStyle(Color.inkSoft).accessibilityIdentifier("status")
            }
            Text("Trips and places only need dates and locations, so they're ready straight away. Holidays and activities need each photo to be read, so I start with the holiday seasons.")
                .foregroundStyle(Color.inkSoft)
            VStack(alignment: .leading, spacing: 4) {
                Toggle("Download photos that are only in iCloud", isOn: $library.downloads).frame(minHeight: 44)
            }
            CalendarSettings()
            if SharingModel.isSetUp { SharingSettings(sharing: library.sharing) }
            if library.skipped > 0 {
                Text("\(library.skipped.formatted()) skipped this time, mostly because there's no copy on this device. I'll try them again.")
                    .font(.small).foregroundStyle(Color.inkMute)
            }
            Text("Reading carries on while the app is open, and picks up where it stopped.").font(.small).foregroundStyle(Color.inkMute)
            Rule()
            VStack(alignment: .leading, spacing: 8) {
                Text("Your data").font(.heading).accessibilityAddTraits(.isHeader)
                DeleteEverything()
                HStack(spacing: 24) { HelpLink(); PrivacyLink() }
            }
        }
    }
}
#endif

struct SharingSettings: View {
    @Bindable var sharing: SharingModel

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle("Share with my other devices", isOn: $sharing.isOn).frame(minHeight: 44).accessibilityIdentifier("sharing")
            Text("What's been read, the tags you've changed, the albums you've described, the rules you've built and what you've decided go through your own iCloud, so your devices split the work and don't suggest the same album twice. The photos themselves aren't sent.")
                .font(.small).foregroundStyle(Color.inkMute)
            Text(sharing.statusText).font(.small).foregroundStyle(Color.inkSoft).accessibilityIdentifier("sharing status")
        }
    }
}

/// Deletes all the app has written down. Asks first, in an alert, because this can sit at the very end of a page.
struct DeleteEverything: View {
    @Environment(LibraryModel.self) private var library
    @State private var isAsking = false
    @State private var isWorking = false
    @State private var isDone = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let news { Text(news).fixedSize(horizontal: false, vertical: true).foregroundStyle(Color.inkSoft).accessibilityIdentifier("everything news") }
            if !isDone {
                Text("Removes what I've read from your photos, your answers, the names, tags, descriptions and rules you've given me, and any face data. Your photos and the albums in Photos aren't touched.")
                    .font(.small).foregroundStyle(Color.inkMute)
                Button("Delete everything") { isAsking = true }.buttonStyle(.quiet).disabled(isWorking).accessibilityIdentifier("delete everything")
            }
        }
        .alert("Delete everything?", isPresented: $isAsking) {
            Button("Keep it", role: .cancel) {}
            Button("Delete", role: .destructive) {
                isWorking = true
                Task {
                    isDone = await library.deleteEverything()
                    isWorking = false
                }
            }
        } message: {
            Text("This removes everything I've noted, here\(SharingModel.isSetUp ? " and in iCloud. Your other devices keep their own copy, so do it on each one" : " on this device").\n\nYour photos and albums stay, but I'll forget I made the albums and may suggest them again. This can't be undone.")
        }
        // Once it's reading again there's something to delete again.
        .onChange(of: library.wantsReading) { _, on in if on { isDone = false } }
    }

    private var news: String? {
        if isWorking { return "Deleting it from this device." }
        let here = isDone ? "Everything's deleted from this device" : nil
        let after = isDone ? " Reading, face matching\(SharingModel.isSetUp ? " and sharing" : "") are off until you turn them on again." : ""
        switch library.sharing.cloudCopy {
        case nil: return here.map { $0 + "." + after }
        case .deleting: return (here.map { $0 + ". " } ?? "") + "Deleting the copy in iCloud."
        case .deleted: return here.map { $0 + " and from iCloud." + after }
        case .unreachable: return (here.map { $0 + ", but " } ?? "") + "I couldn't reach iCloud, so the copy there isn't deleted yet. I'll try again each time you open the app." + after
        case .noAccount: return here.map { $0 + ". It isn't signed in to iCloud, so I couldn't look for a copy there. If you've shared from it before, sign in and delete everything again." + after }
        }
    }
}

struct AboutView: View {
    private static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""

    var body: some View {
        Page {
            HStack(spacing: 16) {
                Image(.mark).resizable().frame(width: 72, height: 72).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Photeligence").font(.display).accessibilityAddTraits(.isHeader)
                    Text("Version \(Self.version)").font(.count).foregroundStyle(Color.inkMute)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Your own devices read your photos, using Apple's built-in model. Place names are looked up on the device too. No account, and no map service.")
                    .foregroundStyle(Color.inkSoft)
                HStack(spacing: 24) { HelpLink(); PrivacyLink() }
            }
            Rule()
            credit("Place names", "Towns from GeoNames, used under the Creative Commons Attribution 4.0 license. Neighborhoods and districts were left out.", "https://www.geonames.org")
            credit("Park outlines", "From the US National Park Service, simplified.", "https://www.nps.gov")
            credit("Activity check", "SigLIP 2 by Google, used under the Apache 2.0 license. Changed: only its image half is here, compressed.", "https://huggingface.co/google/siglip2-base-patch16-224")
            credit("Face matching", "AuraFace by fal, used under the Apache 2.0 license. Changed: only its recognizer is here, compressed. Faces are found with Apple's Vision.", "https://huggingface.co/fal/AuraFace-v1")
            credit("Type", "Fraunces, Caveat and JetBrains Mono, used under the SIL Open Font License 1.1.", "https://openfontlicense.org")
        }
    }

    private func credit(_ name: String, _ text: String, _ link: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name).font(.heading)
            Text(text).foregroundStyle(Color.inkSoft)
            Link(link.replacing("https://", with: "").replacing("www.", with: ""), destination: URL(string: link)!).font(.small).foregroundStyle(Color.rose)
        }
    }
}
