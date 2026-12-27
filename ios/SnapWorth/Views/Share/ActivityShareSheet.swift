import SwiftUI
import UIKit

/// Thin wrapper over `UIActivityViewController` so we can share a rendered card
/// image *and* learn which activity the user completed — SwiftUI's `ShareLink`
/// exposes neither a completion nor the chosen activity, which the
/// `share_card_shared { activity_type }` event needs.
struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    /// Called only when the share actually completes; `activityType` is the raw
    /// UIActivity type (e.g. "com.apple.UIKit.activity.PostToFacebook") or nil.
    var onComplete: ((String?) -> Void)? = nil

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let vc = UIActivityViewController(activityItems: items, applicationActivities: nil)
        vc.completionWithItemsHandler = { activityType, completed, _, _ in
            guard completed else { return }
            onComplete?(activityType?.rawValue)
        }
        return vc
    }

    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

/// A share card's link, as a second item beside the image.
///
/// The card prints `Config.shareCardURL` only as a QR code and in its
/// footer, which nobody can tap: a card sent over Messages or WhatsApp
/// arrived as a picture of a link. Handed over as a URL too, the chat shows
/// a tappable preview of the same `/get/<kind>` redirect, so an install from
/// it still counts under that card's `ct=share_<kind>` campaign.
///
/// The link is offered per destination rather than always (`ShareCardLink`):
/// Instagram, TikTok and Snapchat take the image for a post or a story and
/// have no use for a URL beside it, and Save Image would ignore it at best.
/// What the image looks like is unchanged everywhere.
final class ShareCardLinkItem: NSObject, UIActivityItemSource {
    let url: URL

    init?(kind: ShareCardKind) {
        guard let url = URL(string: Config.shareCardURL(for: kind)) else { return nil }
        self.url = url
    }

    func activityViewControllerPlaceholderItem(_ activityViewController: UIActivityViewController) -> Any {
        url
    }

    func activityViewController(_ activityViewController: UIActivityViewController,
                                itemForActivityType activityType: UIActivity.ActivityType?) -> Any? {
        ShareCardLink.carriesLink(to: activityType?.rawValue) ? url : nil
    }
}

/// Which share destinations receive the card's link. Pure, for the tests.
enum ShareCardLink {
    /// System activities where a URL beside the image does nothing useful.
    /// Copy is here too: it used to put the image alone on the pasteboard,
    /// and two items there paste as only one of them in most apps. AirDrop
    /// because a received URL opens itself in Safari, which is not what
    /// sending someone a picture should do on their phone.
    static let imageOnlyActivities: Set<String> = [
        UIActivity.ActivityType.saveToCameraRoll.rawValue,
        UIActivity.ActivityType.copyToPasteboard.rawValue,
        UIActivity.ActivityType.airDrop.rawValue,
        UIActivity.ActivityType.assignToContact.rawValue,
        UIActivity.ActivityType.print.rawValue,
    ]

    /// Apps that post the image as a photo or a story, by bundle-identifier
    /// prefix so every one of their share extensions is covered: Instagram
    /// (`com.burbn.instagram`, and its Stories/Direct extensions), TikTok
    /// (`com.zhiliaoapp.musically`) and Snapchat (`com.toyopagroup.picaboo`).
    /// The haul slideshow exists for TikTok's photo mode and an Instagram
    /// carousel, and a URL in among its images is not a slide.
    static let imageOnlyAppPrefixes = [
        "com.burbn.instagram",
        "com.instagram.",
        "com.zhiliaoapp.musically",
        "com.toyopagroup.picaboo",
    ]

    /// Everything else — Messages, Mail, WhatsApp, Telegram, Notes —
    /// gets the link. An unknown destination (nil) gets it too: a stray link
    /// is a smaller loss than the tappable one this exists for.
    static func carriesLink(to activityType: String?) -> Bool {
        guard let activityType else { return true }
        if imageOnlyActivities.contains(activityType) { return false }
        return !imageOnlyAppPrefixes.contains { activityType.hasPrefix($0) }
    }

    /// The share items for a card image (or several, in order) from `kind`:
    /// the images, then the link. Main-actor because UIKit's SDK puts
    /// `UIActivityItemSource`, and so the link item, there; every caller is
    /// a view.
    @MainActor
    static func items(_ images: [UIImage], kind: ShareCardKind) -> [Any] {
        guard !images.isEmpty else { return [] }
        var items: [Any] = images
        if let link = ShareCardLinkItem(kind: kind) { items.append(link) }
        return items
    }
}
