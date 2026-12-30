import Contacts
import Faces
import Foundation
import ImageIO

/// Reads names and photos from Contacts. There's no code here, or anywhere in the app, that changes a contact.
enum ContactFaces {
    enum Access { case notAsked, allowed, denied }

    static var access: Access {
        switch CNContactStore.authorizationStatus(for: .contacts) {
        case .notDetermined: .notAsked
        case .denied, .restricted: .denied
        // Everyone, or only the contacts they picked.
        default: .allowed
        }
    }

    static func ask() async -> Access {
        if access == .notAsked { _ = try? await CNContactStore().requestAccess(for: .contacts) }
        return access
    }

    /// The face in each contact photo. Takes a moment, so it's only done when there's someone to name.
    @concurrent static func load() async throws -> [NamedFace] {
        let store = CNContactStore()
        var people: [(id: String, name: String)] = []
        let request = CNContactFetchRequest(keysToFetch: [
            CNContactFormatter.descriptorForRequiredKeys(for: .fullName), CNContactImageDataAvailableKey as CNKeyDescriptor])
        try store.enumerateContacts(with: request) { contact, _ in
            if contact.imageDataAvailable, let name = CNContactFormatter.string(from: contact, style: .fullName) { people.append((contact.identifier, name)) }
        }
        guard !people.isEmpty else { return [] }
        let reader = try await FaceReader()
        var found: [NamedFace] = []
        for person in people {
            try Task.checkCancellation()
            guard let data = try? store.unifiedContact(withIdentifier: person.id, keysToFetch: [CNContactImageDataKey as CNKeyDescriptor]).imageData,
                  let image = picture(data) else { continue }
            // Two faces in one contact photo: no telling which is theirs.
            let faces = (try? await reader.faces(in: image)) ?? []
            if faces.count == 1 { found.append(NamedFace(name: person.name, print: faces[0].print)) }
        }
        return found
    }

    private static func picture(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: FaceReader.pixels] as CFDictionary)
    }
}
