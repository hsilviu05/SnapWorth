import UIKit

// ═══════════════════════════════════════════════════════════════════
// MARK: - Extra photos (1.9.2)
// ═══════════════════════════════════════════════════════════════════
//
// A Pro scan can carry two close-ups beside the item photo: the label and a
// flaw. Both optional, both read in the same model call as the item photo
// (`/scan`'s `tag` and `flaws` parts), and the server ignores both for a free
// caller — which is why the scan screen only offers them to Pro.

/// One of the close-ups, in the order they are sent.
enum ExtraPhotoKind: String, CaseIterable, Identifiable {
    case tag
    case flaws

    var id: String { rawValue }

    /// The slot's name in the extra-photos tray and on the result's strip.
    var title: String {
        switch self {
        case .tag:   return String(localized: "Tag or label", comment: "Extra photo slot")
        case .flaws: return String(localized: "Flaws", comment: "Extra photo slot")
        }
    }

    /// VoiceOver, for the tray's empty slot.
    var addLabel: String {
        switch self {
        case .tag:   return String(localized: "Add a tag or label photo")
        case .flaws: return String(localized: "Add a photo of a flaw")
        }
    }

    /// VoiceOver, for the button that empties a slot.
    var removeLabel: String {
        switch self {
        case .tag:   return String(localized: "Remove the tag or label photo")
        case .flaws: return String(localized: "Remove the flaw photo")
        }
    }

    var systemImage: String {
        switch self {
        case .tag:   return "tag"
        case .flaws: return "bandage"
        }
    }
}

/// The close-ups for one scan, at whatever size they were captured.
struct ScanExtraPhotos {
    var tag: UIImage?
    var flaws: UIImage?

    static let none = ScanExtraPhotos()

    var isEmpty: Bool { tag == nil && flaws == nil }

    var count: Int { (tag == nil ? 0 : 1) + (flaws == nil ? 0 : 1) }

    subscript(kind: ExtraPhotoKind) -> UIImage? {
        get {
            switch kind {
            case .tag:   return tag
            case .flaws: return flaws
            }
        }
        set {
            switch kind {
            case .tag:   tag = newValue
            case .flaws: flaws = newValue
            }
        }
    }

    /// The same close-ups at upload size, for holding behind a "Try again"
    /// without keeping full captures alive (see `ScanViewModel.run`).
    func downscaled() async -> ScanExtraPhotos {
        await Task.detached(priority: .userInitiated) { [tag, flaws] in
            ScanExtraPhotos(
                tag: tag.map { ScanAPIClient.downscale($0, maxEdge: ScanAPIClient.maxUploadEdge) },
                flaws: flaws.map { ScanAPIClient.downscale($0, maxEdge: ScanAPIClient.maxUploadEdge) })
        }.value
    }
}

/// The close-ups as kept on the find (`ScanResult.extraPhotosData`): JPEGs at
/// the stored photo's size, so the result sheet can show them and a re-read
/// can send them again with the stored item photo.
struct StoredExtraPhotos: Codable, Equatable {
    var tag: Data?
    var flaws: Data?

    var isEmpty: Bool { tag == nil && flaws == nil }

    subscript(kind: ExtraPhotoKind) -> Data? {
        get {
            switch kind {
            case .tag:   return tag
            case .flaws: return flaws
            }
        }
        set {
            switch kind {
            case .tag:   tag = newValue
            case .flaws: flaws = newValue
            }
        }
    }

    /// The kinds present, in sending order.
    var kinds: [ExtraPhotoKind] { ExtraPhotoKind.allCases.filter { self[$0] != nil } }

    /// Encoded at storage size, off the main actor. Nil when there is nothing
    /// to keep, so a scan without close-ups writes no blob at all.
    static func storing(_ extras: ScanExtraPhotos) async -> StoredExtraPhotos? {
        guard !extras.isEmpty else { return nil }
        var stored = StoredExtraPhotos()
        for kind in ExtraPhotoKind.allCases {
            if let image = extras[kind] {
                stored[kind] = await ScanAPIClient.encodeForStorage(image)
            }
        }
        return stored.isEmpty ? nil : stored
    }

    /// Decoded for a re-read, off the main actor. A blob that will not decode
    /// is no close-ups rather than a failed re-read.
    func images() async -> ScanExtraPhotos {
        await Task.detached(priority: .userInitiated) { [tag, flaws] in
            ScanExtraPhotos(tag: tag.flatMap(UIImage.init(data:)),
                            flaws: flaws.flatMap(UIImage.init(data:)))
        }.value
    }

    /// A binary property list, not JSON like the other blobs on the find:
    /// these are JPEGs, which JSON would carry as base64 a third larger and
    /// decode through a string.
    /// Decoded for the result sheet's strip, at the stored size and off the
    /// main actor, so the first draw does not decode on it. In sending order;
    /// one that will not decode is left out.
    func decodedForDisplay() async -> [(kind: ExtraPhotoKind, image: UIImage)] {
        let blobs = kinds.compactMap { kind in self[kind].map { (kind, $0) } }
        return await Task.detached(priority: .userInitiated) {
            blobs.compactMap { kind, data in
                ScanAPIClient.decodeForScan(data, maxEdge: ScanAPIClient.maxStoredEdge)
                    .map { (kind: kind, image: $0) }
            }
        }.value
    }

    func encoded() -> Data? {
        guard !isEmpty else { return nil }
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        return try? encoder.encode(self)
    }

    static func decode(_ data: Data?) -> StoredExtraPhotos? {
        guard let data,
              let stored = try? PropertyListDecoder().decode(StoredExtraPhotos.self, from: data),
              !stored.isEmpty else { return nil }
        return stored
    }
}
