import SwiftUI

// MARK: - Privacy Policy

struct PrivacyPolicyView: View {
    var body: some View {
        LegalDocumentView(title: "Privacy Policy", updated: PrivacyPolicy.updated) {
            ForEach(Array(PrivacyPolicy.sections.enumerated()), id: \.offset) { _, section in
                LegalSection(heading: section.heading, text: section.text)
            }
        }
    }
}

/// The shipped privacy policy, as data rather than as view code.
///
/// Hoisted out of the view body so it can be asserted on. It was inline when
/// the web copy at `/privacy` gained a Service Providers section on
/// 2026-09-03 and this one did not: for a week the app — including the link
/// on the paywall — told users their data was not shared with anyone, while
/// photos went to Google on every scan. Nothing could have caught that,
/// because nothing could read this text.
///
/// Change this and `backend/main.py`'s `/privacy` together.
/// `PrivacyPolicyDisclosureTests` fails if a processor goes missing.
enum PrivacyPolicy {
    static let updated = "December 30, 2026"

    /// Every third party that receives user data, by the name a reader would
    /// recognise. The test asserts each appears in `sections`.
    static let processors = ["Railway", "Google", "Gemini", "Apple", "DeviceCheck",
                             "TypeSafe", "TelemetryDeck", "RevenueCat", "Telegram", "Sentry", "Vercel",
                             "Open Library", "UPCitemdb"]

    static let sections: [(heading: String?, text: String)] = [
        (heading: nil, text: """
            SnapWorth ("we", "our", or "us") operates the SnapWorth mobile application. This page informs you of our policies regarding the collection, use, and disclosure of personal data when you use our Service.
            """),
        (heading: "Who We Are", text: """
            SnapWorth is run by Hermeneanu Ionut Silviu, an individual in Romania, who decides how the personal data described in this policy is used: the controller, in the words of the EU General Data Protection Regulation (GDPR). You can reach the controller at \(Config.supportEmail), or by post at Strada Mare 170, 505800 Zarnesti, Brasov, Romania.
            """),
        (heading: "Information We Collect", text: """
            We collect photos you submit for valuation or for a legit check. Photos are sent to our server, processed by an AI model to identify the item and estimate resale value, or to look for the usual signs of a replica, and are not stored after the response is returned.

            If you type a description of an item instead of taking a photo, the text is sent to our server and processed by the same AI model in the same way, and is not stored after the response is returned.

            We collect an anonymous device identifier (UUID) for rate limiting and to limit how many devices can use one subscription. This ID is not linked to your identity, except that if you subscribe it is kept with Apple's record of your purchase, described below.

            To tell a reinstall from a genuinely new device — so a free allowance cannot be reset by deleting and reinstalling — we send Apple's DeviceCheck token when your device first verifies itself. Apple stores two bits against the hardware on our behalf; we store the token to read them. It contains no personal information and cannot identify you.

            Your free scans come back at midnight where you are. To count them that way, the app sends our server your iPhone's time zone (such as Europe/Bucharest) with each free scan and, when the time zone changes, the time of your last scan. We keep the time zone for up to 400 days, so your free scans are counted on the same days, and let it change once a week at most. The time of your last scan is used to carry the day's count across the change and is not kept. The day's free-scan count is kept for about two days.

            In your first week, fixing a wrong answer does not use a free scan. To offer that, our server keeps a fingerprint of the photo you scanned: 128 bits describing its overall pattern of light and dark, from which the photo cannot be rebuilt. We keep it with a keyed tag for your device, so that a fix is given once, for the same photo, from the same device. These are kept until your first week ends. To know when it ends, we keep the time your device was first seen, for up to 400 days.

            If you subscribe, the app sends our server Apple's signed record of your subscription purchase, and sends it again each time it checks your subscription. We verify Apple's signature and keep the record, together with the device identifier above, for up to 400 days after the app last sends it: so that Pro keeps working between app launches, and so that one subscription can be used on only a limited number of devices. It contains the subscription you bought, its price and currency, its purchase and expiry dates, the App Store country, and Apple's identifiers for the purchase. It does not contain your name, email address, Apple ID or payment details. Apple may also tell our server when a subscription renews, lapses or is refunded, and we may ask Apple for a subscription's current status to answer a support request.

            Once Invite a friend is available in the app, our server makes and keeps an invite code for your device, whether or not you open it, and, when someone claims an invite, a record linking the two devices: their identifiers, the code, when it was claimed, and the Apple offer codes handed out. These are kept for up to 400 days, so that each invite is rewarded once and rewards stay within the yearly limit.

            If you turn on Share sale prices to improve estimates (Settings → Privacy; it is off by default), the app sends our server a record for each flip you mark as sold: the estimate SnapWorth gave when you scanned it, with its confidence, the item's category and condition, and whether a brand was identified; the price it sold for and its currency; the scan and sale dates; the App Store country; and the app version. It never sends the photo, the item's name, your notes, the price you paid, or your device identifier. Each record carries a random identifier made for that sale and a random token made for your install, used only to delete your records; we keep a keyed hash of the token, not the token. Records are kept for up to 400 days. Un-marking a sale, or deleting the item or your scan history from the app, deletes its record, even after you turn sharing off. Delete my shared sales in Settings deletes every record your install sent and turns sharing off.

            We collect anonymous usage analytics to understand how the app is used and improve it. Using TelemetryDeck, we record in-app events — such as opening the app, starting a scan, viewing the paywall, and completing a purchase — along with your device model, operating system version, app version, locale, time zone, screen size, and device orientation. The analytics SDK also reports how your accessibility settings are configured — such as Reduce Motion, Bold Text, Increase Contrast and your preferred text size — and counts of how often and on how many separate days you have opened the app. A one-way salted hash is used as an anonymous identifier. This data contains no photos, item names, prices, or advertising identifiers (IDFA), is not linked to your identity, and is never used to track you across other apps or websites. You can turn analytics off at any time in Settings. The app also tells our server when a paywall opens and which feature opened it; the server keeps only daily totals, counting each device once a day, and the same setting turns this off.
            """),
        (heading: "How We Use Your Information", text: """
            Photos are used only to generate the valuation or legit check you requested. Analytics data is used only in aggregate to understand usage and improve the app. Shared sale records are used only to measure how far our estimates are from real sale prices, and to improve them. We do not sell, rent, or share your photos, device identifier, or analytics data with third parties, except for the service providers below and as required by law.
            """),
        (heading: "Legal Bases", text: """
            To give you the valuation, legit check or listing draft you ask for, and to provide a subscription you buy, including checking it with Apple and limiting how many devices use it: to perform our agreement with you (Article 6(1)(b) GDPR).

            Rate limits, the DeviceCheck check that stops a free allowance being reset, the time zone free scans are counted in, the photo fingerprint and first-seen time behind a free fix, the operational record relayed through Telegram, error reports sent to Sentry, the device tags beside each scan tally, and referral records: our legitimate interest in keeping the service secure, working and free of abuse, and in rewarding each invite once (Article 6(1)(f)).

            Anonymous app analytics, subscription analytics through RevenueCat, website analytics, scan tallies, trends and the week's highest-value finds: our legitimate interest in understanding how SnapWorth is used and improving it (Article 6(1)(f)). You can turn app analytics off in Settings at any time, and object to the rest by contacting us.

            Shared sale prices: your consent, given when you turn sharing on (Article 6(1)(a)). Turning it off stops new records, and Delete my shared sales in Settings removes the ones already sent.

            Google Analytics on our website: your consent, given when you press Accept on the website's cookie notice (Article 6(1)(a) GDPR, and the ePrivacy rules on cookies).
            """),
        (heading: "Service Providers", text: """
            Railway. Hosts our server at api.snapworth.eu, so it processes everything the app sends our server, as described above.

            Google (Gemini API). Photos you submit are transmitted to Google's Gemini API, which identifies the item and estimates its resale value, or reads a legit check's close-ups. A description you type instead of a photo is transmitted the same way, and so is a question you ask Ask Tag, with the details of the find it is about (never its photo). The app asks your consent before the first of these is sent. Google processes them under its API terms of service and does not use them to train its models. Photos, descriptions and questions are not retained by us after the response is returned.

            Apple (DeviceCheck). Receives the device token described above, and stores two bits against your hardware so a reinstall does not reset the free allowance.

            TypeSafe (Jev). May receive text about an item to answer a yes/no check on it: when you ask for a listing draft, the draft's title and description with the item name, brand, category and condition it was written from, to check that it does not claim the item is authentic or in better condition than the scan shows; and the brand and model the AI identified with the titles of sold listings found for it, to check that they are the same product. Never the photo, and never your device identifier, name, email address or location.

            Open Library and UPCitemdb. When you scan a barcode, our server sends its digits, and nothing else, to Open Library (for a book's ISBN) or UPCitemdb (for other products) to look up what it is. They never receive the photo, your device identifier, name, email address or location.

            TelemetryDeck. Receives the anonymous usage events described above. It never receives photos, item names, prices, or identifiers.

            RevenueCat. Produces our subscription figures, such as revenue, renewals and cancellations. Each time the app contacts it, it receives a random identifier its software creates for your install, your device's identifier for vendor (an identifier Apple gives one developer's apps on a device, not the advertising identifier), your device model, operating system and app version, language settings and App Store country. If you subscribe, it also receives Apple's signed record of your purchase, described above, and which screen in the app you subscribed from. While we test a change to the app, it also receives which of the versions being compared your install is shown. It never receives photos, item names or scan results, or your name, email address or payment details, and it is not used to track you across other apps or websites. Turning analytics off in Settings turns it off too, from the next time the app starts. When we started using RevenueCat, our server also sent it, once, Apple's current signed record of each subscription it had on file, so that its figures include subscriptions bought before then. It also sent, once, a one-way hash of the pseudonymous identifier our server keeps for each other install it had seen, so that those installs are counted too; RevenueCat cannot trace that hash back to your device.

            Telegram. To monitor the service, operational information may be relayed to the operator through Telegram: the name of an item the AI identified and its estimated price range; and, so that a support request can be answered, a one-way salted hash of your device's attestation key together with that device's scan count, first and last activity dates, and subscription state. The hash is not the device identifier itself and cannot be reversed to it, and it is not an advertising identifier. This operational record is kept for up to 400 days after the device last uses the service or, for a subscription, after the app or Apple last tells us about it. Never the photo, and never your name, email address or location.

            Sentry. When our server hits an error, it sends a report to Sentry, which stores it in its EU region in Frankfurt, Germany, so that we can find and fix the fault: the error and the lines of our code it happened in, the address on our server that was called, your app version, and the server's log lines leading up to the error, which can include the name of an item the AI identified. A report never includes the photo, anything you typed, your device identifier, your IP address or your access tokens. Reports are kept for 30 days.
            """),
        (heading: "Data Retention", text: """
            Photos are not stored after the response is returned. Your scan history is stored on your device and can be deleted at any time from Settings.

            From each scan our server keeps the following, without the photo and without your device identifier: daily counts of scans, categories and brands, and a short list of each day's highest-value scans — the item name the AI gave, its brand, category and estimated price range, and whether it was made on the free or Pro plan. These are kept for 35 days after the day of the scan. The operator can see them, and uses the week's highest-value scans, through Google's Gemini API, to draft ideas for SnapWorth's social-media posts — so a post may mention an item someone scanned, never who scanned it. Beside each category, brand and highest-value scan we also keep a short tag for each device that scanned it: a keyed hash of your device's attestation key, which is neither the device identifier itself nor the hash described under Telegram. It is kept as long as the entry, and used only to count how many different devices stand behind an entry before the app shows it to anyone.

            In the app, everyone can see this week's most-scanned categories and brands, each shown only once at least five scans back it. Pro subscribers also see the week's highest-value finds, shown as brand, category and estimated price range only — never the item name, the photo, or who scanned it. A find is a single scan, so one of yours may appear there.

            The operational record described under Telegram, the subscription record and referral records are kept for up to 400 days after they were last updated, as described above. Messages relayed through Telegram stay in the operator's chat until the operator deletes them.
            """),
        (heading: "Our Website", text: """
            Our website, snapworth.eu, is hosted by Vercel, which processes the IP address of each visit in order to serve the page. Vercel Web Analytics counts page views: the page, the site that linked to it, and the visitor's country, browser, operating system and device type. It uses no cookies and does not identify you or follow you to other sites. When you tap a button that opens the App Store, the page tells our server which button it was, so we can count taps per kind of page; nothing else is sent with it.

            If you press Accept on the website's cookie notice, and only then, the website also loads Google Analytics, which sets cookies (_ga and _ga_ followed by an ID, kept for up to two years) so that Google can tell one visit from the next. It receives the pages you view, the site that linked to you, the App Store buttons you tap, an approximate location derived from your IP address (Google does not store the address itself), and your browser, operating system, device type and screen size. We have turned off Google signals and ad personalisation, so it is not used for advertising or linked to your Google account. An invite code in a page address is replaced with [code] before it is sent. Google Analytics data is kept for 14 months. If you press Reject, nothing is sent to Google. You can change your choice at any time with Cookie settings at the foot of any page; withdrawing it deletes the cookies.

            Without that consent the website sets no cookies. It remembers your answer to the cookie notice, and the home page whether you have hidden its guide, in your browser's local storage. That stays in your browser, is never sent to us, and is removed when you clear the site's data.
            """),
        (heading: "International Transfers", text: """
            Some of the service providers above, including Google, Railway, Vercel, RevenueCat and Telegram, may process data outside the European Economic Area, including in the United States. Where they do, the transfer relies on the safeguards the GDPR provides for it, such as the European Commission's Standard Contractual Clauses or the provider's certification under the EU-U.S. Data Privacy Framework.
            """),
        (heading: "Your Rights", text: """
            You have the right to access the personal data we hold about you, to have it corrected or deleted, to restrict or object to how we use it, to receive it in a portable form, and to withdraw a consent you gave at any time, without affecting what was done before.

            Delete my server data in Settings deletes what our server keeps for your iPhone: its operational record, its last purchase check, the record of a subscription that is no longer active, and any sale prices you shared. We keep what stops a free allowance or an invite reward from being claimed twice (the free-scan counts and the time zone they are counted in, the first-seen time, free-fix records, the DeviceCheck token, referral records and refund records), the record of an active subscription so that Pro keeps working, the device's place on a subscription, which lapses after a month without use, the key your device signs in with, the 35-day scan tallies, and messages already sent to the operator. If you go on using the app, new records are made as described above.

            For any other request, email us from Report a bug in Settings: the email includes your device's support ID when it has one, which is how we find its records. We answer within one month. Your scan history and everything else stored only on your iPhone never reaches us, and you can delete it in Settings.

            You can also complain to a data protection authority: in Romania, the National Supervisory Authority for Personal Data Processing (ANSPDCP, dataprivacy.ro), or the authority where you live or work.
            """),
        (heading: "Children's Privacy", text: """
            SnapWorth is not directed to children under 13. We do not knowingly collect personal information from children under 13.
            """),
        (heading: "Changes to This Policy", text: """
            We may update this Privacy Policy from time to time. Changes are effective when posted in the app.
            """),
        (heading: "Contact", text: "Questions? Email us at \(Config.supportEmail)")
    ]
}

// MARK: - Terms of Service

/// The one paragraph of the Terms that can be made false by someone else.
///
/// Lifted out of the view so a test can read it. Everything else in this
/// document is a statement about how we behave; this is a statement about what
/// Apple grants, and only App Store Connect controls that.
enum TermsCopy {
    /// Deliberately the *rule*, not today's offer.
    ///
    /// This used to promise "a 3-day free trial". Change the introductory
    /// offer in App Store Connect — to a paid one, or to none — and these
    /// Terms become a promise the app does not keep, with no release in
    /// between to catch it. The paywall reads the live offer from StoreKit
    /// (`IntroOffer`), so that is where the specifics belong, and where the
    /// user sees them before Apple charges anything.
    static let subscriptions = """
        SnapWorth offers auto-renewing subscriptions (monthly and yearly). Subscriptions are charged to your Apple ID account. You can cancel at any time in your device's subscription settings. Cancellation takes effect at the end of the current billing period. Any introductory offer is available to new subscribers only; its length, its price, and whether it is free are shown on the subscription screen and confirmed by the App Store before you are charged.
        """
}

struct TermsOfServiceView: View {
    var body: some View {
        LegalDocumentView(title: "Terms of Service", updated: "November 2, 2026") {
            LegalSection(heading: nil, text: """
                By downloading or using SnapWorth you agree to these Terms. If you disagree, please do not use the app.
                """)

            LegalSection(heading: "Use of Service", text: """
                SnapWorth provides AI-generated resale value estimates for informational purposes only. Estimates are not guarantees of actual sale prices. We are not responsible for any financial decisions made based on our estimates.
                """)

            LegalSection(heading: "Subscriptions", text: TermsCopy.subscriptions)

            LegalSection(heading: "Payments and Refunds", text: """
                All purchases are made through the App Store and processed by Apple. We never see or store your payment details. Refunds are handled by Apple under its own policies; you can request one at reportaproblem.apple.com. When Apple refunds a subscription, the Pro access it paid for ends.
                """)

            LegalSection(heading: "Prohibited Use", text: """
                You may not use SnapWorth to submit illegal content, attempt to reverse-engineer the service, or abuse the rate limits.
                """)

            LegalSection(heading: "Disclaimer", text: """
                THE SERVICE IS PROVIDED "AS IS" WITHOUT WARRANTIES OF ANY KIND. TO THE MAXIMUM EXTENT PERMITTED BY LAW, WE DISCLAIM ALL WARRANTIES, EXPRESS OR IMPLIED.
                """)

            LegalSection(heading: "Contact", text: "SnapWorth is provided by Hermeneanu Ionut Silviu, Strada Mare 170, 505800 Zarnesti, Brasov, Romania. Questions? Email us at \(Config.supportEmail)")
        }
    }
}

// MARK: - Shared layout

private struct LegalDocumentView<Content: View>: View {
    /// A key, not a `String`: `.navigationTitle` shows a `String` as it is,
    /// so the large title read "Privacy Policy" in every language, above a
    /// translated "Last updated".
    let title: LocalizedStringKey
    let updated: String
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text(String(localized: "Last updated: \(updated)"))
                    .font(.snapCaption)
                    .foregroundStyle(Color.snapWarmGray)

                content
            }
            .padding(20)
            .padding(.bottom, 32)
        }
        .background(Color.snapBackground)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.large)
    }
}

private struct LegalSection: View {
    let heading: String?
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let heading {
                Text(heading)
                    .font(.dmSans(15, weight: .semibold))
                    .foregroundStyle(Color.snapEspresso)
                    // Both documents are roughly a thousand words of continuous
                    // prose reachable from the paywall, and neither had a single
                    // header trait — so the Headings rotor found nothing and the
                    // only way to reach "Service Providers" was to swipe through
                    // every paragraph before it. The trait is used correctly in
                    // four other views, so this was an omission, not a
                    // convention.
                    .accessibilityAddTraits(.isHeader)
            }
            Text(text)
                .font(.snapBody)
                .foregroundStyle(Color.snapWarmGray)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
