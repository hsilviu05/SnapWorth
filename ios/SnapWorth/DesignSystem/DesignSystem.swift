import SwiftUI
import UIKit

// ═══════════════════════════════════════════════════════════════════
// MARK: - Color Palette
// ═══════════════════════════════════════════════════════════════════
// The palette is defined once as light/dark pairs and resolved per trait
// collection at render time. Call sites keep using the same `Color.snapX`
// names they always have — they simply became theme-aware.
//
// The warm identity is preserved in dark mode by *re-grounding* rather than
// inverting: espresso becomes the surface, cream becomes the ink, and the
// accents are lifted just enough to hold contrast on a dark ground.

extension Color {
    /// Resolves per interface style at render time, so a single token serves
    /// both themes without any view needing to know which one is active.
    /// Also honours Increased Contrast when a higher-contrast pair is given.
    static func snapAdaptive(
        light: Color,
        dark: Color,
        lightHighContrast: Color? = nil,
        darkHighContrast: Color? = nil
    ) -> Color {
        Color(UIColor { traits in
            let increased = traits.accessibilityContrast == .high
            switch (traits.userInterfaceStyle, increased) {
            case (.dark, true):  return UIColor(darkHighContrast ?? dark)
            case (.dark, false): return UIColor(dark)
            case (_, true):      return UIColor(lightHighContrast ?? light)
            default:             return UIColor(light)
            }
        })
    }

    // ── The light-side hexes, so a test can read them ───────────────────────
    //
    // The dark ones live in `SnapDarkHex`, in the shared widget model, because
    // the extension needs them too. These are app-only, but they are pulled
    // out for the same reason: a `Color` cannot be measured, and every
    // contrast failure this palette has had — `snapWarmGray` at 3.1:1 on
    // cream, cream at 3.18:1 on a terracotta fill, cream ink at 1.46:1 on a
    // dark-mode amber badge — was invisible to the compiler and to every test.
    // As strings, `WidgetPaletteTests`-style assertions can compute the ratios
    // and fail the build.
    enum SnapLightHex {
        static let background = "FBF7F2"
        static let card = "FFFFFF"
        static let terracotta = "D96C47"
        static let terracottaHC = "BE5433"
        static let terracottaText = "B34D2E"
        static let terracottaTextHC = "94381D"
        static let sage = "6F8F6B"
        static let sageHC = "4F6E4B"
        static let sageText = "4F6E4B"
        static let sageTextHC = "3C5539"
        static let amber = "EBB868"
        static let espresso = "2B211C"
        static let espressoHC = "1A120E"
        static let warmGray = "6E6055"
        static let warmGrayHC = "544840"
        static let border = "EFE6DC"
    }

    // Backgrounds
    static let snapBackground = snapAdaptive(
        light: Color(hex: SnapLightHex.background),   // warm cream
        dark:  Color(hex: SnapDarkHex.ground)  // deep espresso ground
    )
    static let snapCard = snapAdaptive(
        light: Color(hex: SnapLightHex.card),
        dark:  Color(hex: SnapDarkHex.card)   // raised warm surface
    )

    // Accents — lifted in dark so they stay legible on a dark ground
    static let snapTerracotta = snapAdaptive(
        light: Color(hex: SnapLightHex.terracotta), dark: Color(hex: SnapDarkHex.terracotta),
        lightHighContrast: Color(hex: SnapLightHex.terracottaHC)
    )
    static let snapSage = snapAdaptive(     // money / positive values
        light: Color(hex: SnapLightHex.sage), dark: Color(hex: SnapDarkHex.sage),
        lightHighContrast: Color(hex: SnapLightHex.sageHC)
    )
    static let snapAmber = snapAdaptive(    // badges / highlights
        light: Color(hex: SnapLightHex.amber), dark: Color(hex: SnapDarkHex.amber)
    )

    // ── Terracotta has three jobs and they want three different values ──────
    //
    // `snapTerracotta` is the brand colour, and as a *foreground* it measures
    // 3.39:1 on a white card and 3.18:1 on the cream ground — fine for a
    // border or a stroke, which WCAG holds to 3:1, and under AA's 4.5:1 for
    // every one of the ~30 labels drawn in it: the keyboard toolbar's "Done"
    // (the only way off the money keypad), every error message, "Edit",
    // "Regenerate".
    //
    // As a *fill* under the fixed cream of `snapOnAccent` it is worse: 3.18:1
    // in light and 2.49:1 in dark, and 4.37:1 even under Increased Contrast.
    // That is every primary button in the app.
    //
    // A fill and a foreground pull in opposite directions — a foreground on a
    // light ground wants darkening, a fill under cream wants darkening too but
    // much further, and on a dark ground the foreground wants *lifting*. One
    // token cannot do all three, so it does not: the brand value stays put for
    // borders, strokes, icons and tints, and text and fills get their own.

    /// Terracotta as text. 5.23:1 on a white card, 4.90:1 on the cream ground.
    ///
    /// The dark-mode value is unchanged — `snapTerracotta` already measures
    /// 6.38:1 on a dark card, because the adaptive pair was only ever wrong on
    /// the light side.
    static let snapTerracottaText = snapAdaptive(
        light: Color(hex: SnapLightHex.terracottaText), dark: Color(hex: SnapDarkHex.terracotta),
        lightHighContrast: Color(hex: SnapLightHex.terracottaTextHC)
    )

    /// Terracotta as a filled surface with `snapOnAccent` on top. 5.43:1.
    ///
    /// Fixed rather than adaptive, and deliberately: the ink on it is fixed
    /// cream in both themes, so the fill has to clear AA against cream in both
    /// themes too, and there is exactly one value that does. Shared with the
    /// widget extension via `SnapDarkHex`, so a Home Screen tile and a button
    /// in the app are the same terracotta.
    static let snapTerracottaFill = Color(hex: SnapDarkHex.terracottaFill)

    /// Sage as text. 5.73:1 on a white card, 5.37:1 on the cream ground.
    ///
    /// Sage is the money colour — every estimate, every profit figure, every
    /// total — and as a foreground the brand value measures **3.38:1** on the
    /// ground and 3.61:1 on a card. So in light mode every number the app
    /// exists to show was under AA. A contrast test caught this; no finder
    /// did, because the reported symptom was the *diluted* sage in the
    /// History and Flips captions at 2.09:1, and the undiluted case looked
    /// fine by comparison.
    ///
    /// Same split as terracotta, for the same reason: the brand value stays
    /// for the 10% tints, the strokes and the progress bars, all of which are
    /// non-text and clear 3:1 comfortably.
    static let snapSageText = snapAdaptive(
        light: Color(hex: SnapLightHex.sageText), dark: Color(hex: SnapDarkHex.sage),
        lightHighContrast: Color(hex: SnapLightHex.sageTextHC)
    )

    /// Ink for anything drawn on `snapAmber`. Fixed dark: amber stays light in
    /// both themes, so ink that follows the theme inverts to light-on-light.
    /// `snapEspresso` on `snapAmber` measured 1.46:1 in dark mode — the plan
    /// card's "SAVE 33%" badge, functionally invisible.
    static let snapOnAmber = Color(hex: SnapLightHex.espresso)

    // Text — `snapWarmGray` was 3.1:1 on cream (below WCAG AA); darkened to
    // 5.7:1 while keeping the warmth.
    static let snapEspresso = snapAdaptive(
        light: Color(hex: SnapLightHex.espresso), dark: Color(hex: SnapDarkHex.espresso),
        lightHighContrast: Color(hex: SnapLightHex.espressoHC), darkHighContrast: .white
    )
    static let snapWarmGray = snapAdaptive(
        light: Color(hex: SnapLightHex.warmGray), dark: Color(hex: SnapDarkHex.warmGray),
        lightHighContrast: Color(hex: SnapLightHex.warmGrayHC), darkHighContrast: Color(hex: "D6CCC3")
    )

    /// Border hexes, named because the contrast tests need them.
    ///
    /// `SnapLightHex.border` already existed and `snapBorder` did not use it,
    /// which is a drift waiting to happen. The dark values cannot go in
    /// `SnapDarkHex`: that enum is inside the byte-identical shared widget
    /// block, so a member added there has to be added to the widget extension
    /// in the same commit.
    enum SnapBorderHex {
        static let light = SnapLightHex.border          // EFE6DC
        static let dark = "342A24"
        static let lightHighContrast = "D3C4B4"
        static let darkHighContrast = "4C3E35"
    }

    /// The boundary of a *control*, as distinct from a divider.
    ///
    /// `snapBorder` measures 1.23:1 against the white card and 1.21:1 against
    /// the dark one. That is correct for a hairline between two rows of a list
    /// — a divider is decoration, and WCAG exempts it. It is not enough for
    /// the edge that says "this is a thing you can pick", which 1.4.11 holds
    /// to 3:1, and on the paywall that edge is the *only* affordance an
    /// unselected plan has: the radio's inner dot is drawn when selected, the
    /// ring and the card outline were both this token, so the Monthly card's
    /// price and title floated with nothing marking them as an alternative.
    /// Increase Contrast did not rescue it either — the high-contrast pair is
    /// 1.70:1 and 1.66:1, a setting whose entire purpose is control edges.
    ///
    /// Both values are the *lowest* that clear 3:1 on their card, so this is
    /// as small a visual change as a correct one can be: 9C8875 is 3.39:1 on
    /// white, 7A6759 is 3.16:1 on #221B17. The high-contrast pair goes further
    /// up, to 4.13:1 and 5.01:1, because a user who turned that on is asking
    /// for more than the minimum.
    enum SnapControlBorderHex {
        static let light = "9C8875"
        static let dark = "7A6759"
        static let lightHighContrast = "8A7A6C"
        static let darkHighContrast = "9C8875"
    }

    // Borders / dividers
    static let snapBorder = snapAdaptive(
        light: Color(hex: SnapBorderHex.light), dark: Color(hex: SnapBorderHex.dark),
        lightHighContrast: Color(hex: SnapBorderHex.lightHighContrast),
        darkHighContrast: Color(hex: SnapBorderHex.darkHighContrast)
    )

    /// Use for the edge of anything the user can pick. See `SnapControlBorderHex`.
    static let snapControlBorder = snapAdaptive(
        light: Color(hex: SnapControlBorderHex.light),
        dark: Color(hex: SnapControlBorderHex.dark),
        lightHighContrast: Color(hex: SnapControlBorderHex.lightHighContrast),
        darkHighContrast: Color(hex: SnapControlBorderHex.darkHighContrast)
    )

    /// Camera screen background — deliberately dark in *both* themes; the
    /// viewfinder is a dark surface by design, not by theme.
    static let snapCharcoal = Color(hex: SnapDarkHex.charcoal)

    /// Content that always sits on `snapCharcoal` (camera chrome). Fixed cream
    /// so it never inverts to dark-on-dark when the system theme flips.
    static let snapOnCharcoal = Color(hex: SnapDarkHex.cream)

    /// The capsule behind a label drawn over the live camera: the free-scan
    /// counter, streak, hint, run control and entry pills, and Haul's and
    /// Rack's. One value so the set stays one style.
    ///
    /// 0.65, up from 0.5. The ground is whatever the camera sees, so the worst
    /// case is white: cream at 0.9 on 0.5 over white measured 2.89:1, on 0.65
    /// it is 4.55:1, which meets AA for the caption size these use. Over mid
    /// grey or darker it was never the problem.
    static let snapCameraScrim = Color.snapCharcoal.opacity(0.65)

    /// Content that always sits on a *filled accent* surface — primary button
    /// labels on terracotta. Fixed cream: the accent is dark enough in both
    /// themes that the label must not follow the theme.
    ///
    /// Only while the accent is at full opacity. A *dimmed* accent composites
    /// toward whatever is behind it, so on a light ground it stops being a dark
    /// surface and cream stops reading on it — see `PrimaryButton`, which
    /// switches to `snapEspresso` when disabled.
    static let snapOnAccent = Color(hex: SnapDarkHex.cream)

    /// The travelling highlight on a loading skeleton.
    ///
    /// A darkening sweep on light surfaces, a warm cream sweep on dark ones.
    /// It was `Color.white` in both, which is two separate failures: invisible
    /// on the light skeleton (a 1.09:1 peak, so the placeholder was a static
    /// block and a slow decode looked identical to a missing image), and a
    /// cold pure-white flare at 7.23:1 on the warm dark card — a neutral white
    /// introduced into a palette whose stated principle is that the warm
    /// identity is preserved by re-grounding rather than by neutral whites.
    ///
    /// Routed through `snapEspresso` rather than given its own hexes, because
    /// "ink that follows the theme" is exactly what a sweep needs to be, and a
    /// second copy of the same pair would be a second thing to keep in step.
    static let snapShimmer = snapEspresso

    /// Card shadow colour (light: rgba 120,80,50,0.08).
    ///
    /// The warm brown was the only colour in the palette not routed through
    /// `snapAdaptive`, and its luminance (0.0996) is *higher* than the dark
    /// ground's (0.0065) — so in dark mode the "shadow" was a lightening halo
    /// that composited to #1F1712 and left the card at 1.04:1 against it: less
    /// distinguishable from the card than the plain background is at 1.09:1.
    /// The shadow was working against separation, not for it.
    ///
    /// Black in dark mode fixes the direction but cannot fix the problem. A
    /// drop shadow separates by darkening the ground, and this ground is
    /// already near-black: even at 45% the halo reaches 1.16:1 against the
    /// card. That is why `SnapCardModifier` draws a hairline in dark mode —
    /// see `snapCardEdge`.
    static let snapCardShadow = snapAdaptive(
        light: Color(red: 120/255, green: 80/255, blue: 50/255),
        dark: .black
    )

    /// The edge that gives a card a boundary where a shadow cannot.
    ///
    /// `.clear` in light mode on purpose: there the shadow composites to
    /// #F1EAE3 and does its job, and adding a stroke would change every card
    /// in the app for no gain. #584840 is 1.95:1 against the dark card —
    /// an edge you can see, not an outline you notice.
    static let snapCardEdge = snapAdaptive(light: .clear, dark: Color(hex: "584840"))

    // ── Hex initialiser ──────────────────────────────────────────────
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let r, g, b: Double
        switch hex.count {
        case 6:
            r = Double((int >> 16) & 0xFF) / 255
            g = Double((int >>  8) & 0xFF) / 255
            b = Double((int      ) & 0xFF) / 255
        default:
            r = 1; g = 1; b = 1
        }
        self.init(red: r, green: g, blue: b)
    }
}

// ═══════════════════════════════════════════════════════════════════
// MARK: - Typography
// ═══════════════════════════════════════════════════════════════════
// Fraunces (serif, for headlines & numbers) and DM Sans (for body/UI)
// are bundled in the Fonts/ directory and registered via UIAppFonts.
// SF fallbacks are used if the font files are missing.

extension Font {
    // ── Fraunces ─────────────────────────────────────────────────────
    /// - Parameter style: the text style this size is anchored to. Everything
    ///   scales from it, so a user's Larger Text setting reaches the whole app.
    static func fraunces(
        _ size: CGFloat,
        weight: Font.Weight = .regular,
        relativeTo style: Font.TextStyle = .body
    ) -> Font {
        let effective = UIAccessibility.isBoldTextEnabled ? _bolder(weight) : weight
        let postscriptName: String
        switch effective {
        case .bold, .heavy, .black: postscriptName = "Fraunces-Bold"
        case .semibold:             postscriptName = "Fraunces-SemiBold"
        default:                    postscriptName = "Fraunces-Regular"
        }
        // Fall back to system serif if the font file isn't bundled yet
        if UIFont(name: postscriptName, size: size) != nil {
            return .custom(postscriptName, size: size, relativeTo: style)
        }
        return _scaled(
            UIFont.systemFont(ofSize: size, weight: _uiWeight(weight))
                .withDesign(.serif),
            relativeTo: style
        )
    }

    // ── DM Sans (variable font — resolved to a concrete face, cached) ───────
    static func dmSans(
        _ size: CGFloat,
        weight: Font.Weight = .regular,
        relativeTo style: Font.TextStyle = .body
    ) -> Font {
        // Bold Text accessibility setting: custom faces don't get it for free,
        // so step the requested weight up one notch.
        let effective = UIAccessibility.isBoldTextEnabled ? _bolder(weight) : weight
        if let name = _dmSansFontName(for: effective) {
            // `.custom(_:size:relativeTo:)` scales via the SwiftUI environment,
            // so `.dynamicTypeSize(...)` clamps are honoured. Do not substitute
            // UIFontMetrics here — it reads the global content size category and
            // silently ignores per-view clamps.
            return .custom(name, size: size, relativeTo: style)
        }
        return _scaled(UIFont.systemFont(ofSize: size, weight: _uiWeight(effective)),
                       relativeTo: style)
    }

    // ── Convenience aliases ───────────────────────────────────────────
    // Each is anchored to the text style that matches its role, so Dynamic Type
    // scales headlines and body copy at their correct respective rates.
    static let snapHeadline   = fraunces(28, weight: .bold,     relativeTo: .title)
    static let snapTitle      = fraunces(22, weight: .semibold, relativeTo: .title2)
    static let snapValueHero  = fraunces(44, weight: .bold,     relativeTo: .largeTitle)
    static let snapBody       = dmSans(15,                      relativeTo: .subheadline)
    static let snapBodyMedium = dmSans(15, weight: .medium,     relativeTo: .subheadline)
    static let snapCaption    = dmSans(13,                      relativeTo: .footnote)
    static let snapLabel      = dmSans(13, weight: .semibold,   relativeTo: .caption)
    static let snapButton     = dmSans(17, weight: .semibold,   relativeTo: .headline)
}

/// Resolved PostScript names for DM Sans, keyed by weight. Descriptor lookup is
/// comparatively expensive, so the resolved *name* is cached — not a sized font,
/// which would defeat Dynamic Type.
private let _dmSansNameCache = NSCache<NSString, NSString>()

private func _dmSansFontName(for weight: Font.Weight) -> String? {
    let uiWeight = _uiWeight(weight)
    let key = "\(uiWeight.rawValue)" as NSString
    if let cached = _dmSansNameCache.object(forKey: key) { return cached as String }

    let desc = UIFontDescriptor(fontAttributes: [.family: "DM Sans"])
        .addingAttributes([.traits: [UIFontDescriptor.TraitKey.weight: uiWeight.rawValue]])
    let uiFont = UIFont(descriptor: desc, size: 17)
    guard uiFont.familyName.lowercased().contains("dm sans") else { return nil }
    _dmSansNameCache.setObject(uiFont.fontName as NSString, forKey: key)
    return uiFont.fontName
}

/// Last-resort scaling for the system fallback face, used only when the bundled
/// font is missing. Anchors to the text style so it still tracks Dynamic Type.
private func _scaled(_ base: UIFont, relativeTo style: Font.TextStyle) -> Font {
    Font(UIFontMetrics(forTextStyle: style.uiTextStyle).scaledFont(for: base))
}

/// One step up the weight scale, for the Bold Text accessibility setting.
private func _bolder(_ weight: Font.Weight) -> Font.Weight {
    switch weight {
    case .regular, .light, .thin, .ultraLight: return .medium
    case .medium:                              return .semibold
    default:                                   return .bold
    }
}

private func _uiWeight(_ weight: Font.Weight) -> UIFont.Weight {
    switch weight {
    case .bold, .heavy, .black: return .bold
    case .semibold:             return .semibold
    case .medium:               return .medium
    default:                    return .regular
    }
}

private extension UIFont {
    /// Best-effort design variant; returns self when the design is unavailable.
    func withDesign(_ design: UIFontDescriptor.SystemDesign) -> UIFont {
        guard let desc = fontDescriptor.withDesign(design) else { return self }
        return UIFont(descriptor: desc, size: pointSize)
    }
}

extension Font.TextStyle {
    /// Bridge to the UIKit text style, needed for `UIFontMetrics` scaling.
    var uiTextStyle: UIFont.TextStyle {
        switch self {
        case .largeTitle:  return .largeTitle
        case .title:       return .title1
        case .title2:      return .title2
        case .title3:      return .title3
        case .headline:    return .headline
        case .subheadline: return .subheadline
        case .callout:     return .callout
        case .footnote:    return .footnote
        case .caption:     return .caption1
        case .caption2:    return .caption2
        case .body:        return .body
        @unknown default:  return .body
        }
    }
}

// Shared currency formatter — NumberFormatter is expensive to allocate
extension NumberFormatter {
    static let snapCurrency: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.currencyCode = "USD"
        f.locale = Locale(identifier: "en_US")
        f.maximumFractionDigits = 0
        return f
    }()

    /// Money to the cent, for figures that are printed as arithmetic.
    ///
    /// `snapCurrency` drops the fraction, which is right for a valuation
    /// *range* — "$45–$90" is an estimate and cents would imply a precision it
    /// does not have. It is wrong for Thrift Flip, which subtracts fees and a
    /// shop price from a resale price and shows the user every line of it: each
    /// row rounded independently, so the visible rows did not reconcile with
    /// the visible total. Resale $20.75, fees $3.15, paid $10.40 printed as
    /// "$21 − $3 − $10" above a "Net profit" of $7, and $21 − $3 − $10 is $8.
    ///
    /// Worse at the decision boundary: any net profit under a dollar printed as
    /// "$0" while the headline stayed green, because `isProfitable` is the
    /// exact `netProfit > 0`. A 1-cent profit read "Worth flipping · $0
    /// profit".
    static let snapCurrencyCents: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.currencyCode = "USD"
        f.locale = Locale(identifier: "en_US")
        f.minimumFractionDigits = 2
        f.maximumFractionDigits = 2
        return f
    }()
}

// ═══════════════════════════════════════════════════════════════════
// MARK: - View Modifiers
// ═══════════════════════════════════════════════════════════════════

struct SnapCardModifier: ViewModifier {
    // Deliberately not Liquid Glass on iOS 26. Apple's guidance keeps glass
    // for the controls and navigation that float above content; a card *is*
    // the content, and a grid of glass cards both reads worse (the price and
    // name sit on whatever blurs behind them) and costs a glass pass per card
    // while scrolling.
    func body(content: Content) -> some View {
        content
            .background(Color.snapCard)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            // Drawn under the shadow so the shadow is cast by the whole card,
            // edge included, exactly as before in light mode — where the edge
            // is `.clear` and this line changes nothing.
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(Color.snapCardEdge, lineWidth: 1)
            )
            .shadow(
                color: Color.snapCardShadow.opacity(0.08),
                radius: 24, x: 0, y: 8
            )
    }
}

extension View {
    func snapCard() -> some View { modifier(SnapCardModifier()) }

    func snapSectionHeader() -> some View {
        self
            .font(.snapLabel)
            .foregroundStyle(Color.snapWarmGray)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// ═══════════════════════════════════════════════════════════════════
// MARK: - Pressable Button Style
// ═══════════════════════════════════════════════════════════════════
// A tactile press response used app-wide: a subtle scale + dim on press,
// with a spring back. Gives every primary/ghost/chip button the same feel.

struct PressableButtonStyle: ButtonStyle {
    var scale: CGFloat = 0.97

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

// ═══════════════════════════════════════════════════════════════════
// MARK: - Primary Button
// ═══════════════════════════════════════════════════════════════════

struct PrimaryButton: View {
    let title: LocalizedStringKey
    var isLoading: Bool = false
    let action: () -> Void

    // `.disabled()` applied by a caller lands here, and nothing used to read
    // it — so a button SwiftUI had already made inert still rendered at full
    // terracotta and animated on press. On the paywall that meant a CTA that
    // looked buyable and did nothing when StoreKit failed to return products.
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            ZStack {
                if isLoading {
                    ProgressView()
                        .tint(Color.snapOnAccent)
                } else {
                    Text(title)
                        // The font every other button carries (`GhostButton`,
                        // the empty states' capsules). Without it the label
                        // fell back to the system body face, regular weight:
                        // the paywall's and onboarding's main action read
                        // thinner than the secondary button beneath it.
                        .font(.snapButton)
                        // `snapOnAccent` is fixed cream because "the accent is
                        // dark enough in both themes that the label must not
                        // follow the theme" — true at full opacity (5.43:1).
                        // At 40% over a light ground the accent is no longer
                        // dark: it composites to #DAB1A3, and cream on that is
                        // 1.82:1. The label did not read as disabled, it
                        // vanished, leaving a blank pale-peach capsule — and
                        // that is the paywall CTA when StoreKit returns no
                        // products, so the user could not tell what the button
                        // would have done, only that something was missing.
                        //
                        // The premise fails with the surface, so the ink has to
                        // follow the theme once the surface does: 8.07:1 light,
                        // 10.50:1 dark, and ≥ 9.49:1 in both high-contrast
                        // variants.
                        //
                        // Dimming the whole button instead — the obvious fix —
                        // is worse in both directions: 2.16:1 in light mode at
                        // 0.5, still a failure, and it drags dark mode down
                        // from 10.50:1 to 3.03:1 by dimming a cream label
                        // toward a dark ground. The fill keeps the dim; only
                        // the ink changes.
                        .foregroundStyle(isEnabled ? Color.snapOnAccent
                                                   : Color.snapEspresso)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: 56)          // min, not fixed: grows with Dynamic Type
            .modifier(PrimaryFill(isEnabled: isEnabled))
        }
        .buttonStyle(PressableButtonStyle(scale: isEnabled ? 0.97 : 1))
        .disabled(isLoading)
        .animation(.easeInOut(duration: 0.2), value: isEnabled)
        .animation(.easeInOut(duration: 0.2), value: isLoading)
    }
}

/// Terracotta-tinted Liquid Glass on iOS 26, the solid capsule before it. The
/// tint keeps the full fill's opacity rules, so the label contrast notes in
/// `PrimaryButton` still hold.
private struct PrimaryFill: ViewModifier {
    let isEnabled: Bool

    func body(content: Content) -> some View {
        let fill = Color.snapTerracottaFill.opacity(isEnabled ? 1 : 0.4)
        if #available(iOS 26, *) {
            content.glassEffect(
                isEnabled ? .regular.tint(fill).interactive() : .regular.tint(fill),
                in: Capsule())
        } else {
            content
                .background(fill)
                .clipShape(Capsule())
        }
    }
}

// ═══════════════════════════════════════════════════════════════════
// MARK: - Ghost Button
// ═══════════════════════════════════════════════════════════════════

struct GhostButton: View {
    let title: LocalizedStringKey
    var isLoading: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                if isLoading {
                    ProgressView()
                        .tint(Color.snapTerracotta)
                } else {
                    Text(title)
                        .font(.snapButton)
                        .foregroundStyle(Color.snapTerracottaText)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .modifier(GhostGlass())
            .overlay(
                Capsule()
                    .strokeBorder(Color.snapTerracotta, lineWidth: 1.5)
            )
        }
        .buttonStyle(PressableButtonStyle())
        .disabled(isLoading)
    }
}

/// Clear Liquid Glass behind the outline on iOS 26; nothing before it.
private struct GhostGlass: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.glassEffect(.regular.interactive(), in: Capsule())
        } else {
            content
        }
    }
}

// ═══════════════════════════════════════════════════════════════════
// MARK: - Chip
// ═══════════════════════════════════════════════════════════════════

struct ChipView: View {
    let label: String
    var color: Color = Color.snapBorder
    var textColor: Color = Color.snapEspresso

    var body: some View {
        Text(label)
            .font(.snapLabel)
            .foregroundStyle(textColor)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(color)
            .clipShape(Capsule())
    }
}

// ═══════════════════════════════════════════════════════════════════
// MARK: - Value Range Hero
// ═══════════════════════════════════════════════════════════════════

struct ValueRangeView: View {
    let low: Double
    let high: Double
    /// Rolls the digits up from zero when the view first appears. Off for a
    /// range that is only ever seen blurred, where the roll would be wasted.
    var countsUp = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasCountedUp = false

    private var rolling: Bool { countsUp && !hasCountedUp && !reduceMotion }

    private static func formatted(low: Double, high: Double) -> String {
        guard low.isFinite && high.isFinite else {
            return String(localized: "Price unavailable")
        }
        let fmt = NumberFormatter.snapCurrency
        let lo = fmt.string(from: NSNumber(value: low))  ?? "$\(Int(low))"
        let hi = fmt.string(from: NSNumber(value: high)) ?? "$\(Int(high))"
        return "\(lo)–\(hi)"
    }

    var body: some View {
        Text(rolling ? Self.formatted(low: 0, high: 0)
                     : Self.formatted(low: low, high: high))
            .font(.snapValueHero)
            .foregroundStyle(Color.snapSageText)
            .minimumScaleFactor(0.6)
            .lineLimit(1)
            // Digits roll rather than cross-fade, both for the count-up and
            // when a condition chip re-prices the range.
            .contentTransition(.numericText(value: high))
            .snapAnimation(.smooth(duration: 0.7), value: [low, high])
            // VoiceOver reads the real range even mid-roll.
            .accessibilityLabel(Self.formatted(low: low, high: high))
            .task {
                guard rolling else { return }
                // Lets a presenting sheet or reveal spring settle first, so the
                // roll is seen rather than finished behind the transition.
                // 250 ms was too short for the zoom out of a My Finds card:
                // the digits rolled while the card was still cross-fading
                // into the sheet, so "$0–$0" and half-rolled digits showed
                // through the fade. The zoom takes about half a second.
                try? await Task.sleep(for: .milliseconds(550))
                withAnimation(.smooth(duration: 0.7)) { hasCountedUp = true }
            }
    }
}

/// One likely price, as the result's headline (1.13): the same face, colour
/// and roll as `ValueRangeView`, with one number where that has two. The
/// range goes under it as a second line, which the caller draws.
struct LikelyPriceView: View {
    let price: Double
    var countsUp = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasCountedUp = false

    private var rolling: Bool { countsUp && !hasCountedUp && !reduceMotion }

    static func formatted(_ price: Double) -> String {
        guard price.isFinite else { return String(localized: "Price unavailable") }
        return NumberFormatter.snapCurrency.string(from: NSNumber(value: price)) ?? "$\(Int(price))"
    }

    var body: some View {
        Text(Self.formatted(rolling ? 0 : price))
            .font(.snapValueHero)
            .foregroundStyle(Color.snapSageText)
            .minimumScaleFactor(0.6)
            .lineLimit(1)
            .contentTransition(.numericText(value: price))
            .snapAnimation(.smooth(duration: 0.7), value: price)
            // VoiceOver reads the real price even mid-roll.
            .accessibilityLabel(Self.formatted(price))
            .task {
                guard rolling else { return }
                // The same pause as `ValueRangeView`, for the same reason.
                try? await Task.sleep(for: .milliseconds(550))
                withAnimation(.smooth(duration: 0.7)) { hasCountedUp = true }
            }
    }
}

// ═══════════════════════════════════════════════════════════════════
// MARK: - Confidence Badge
// ═══════════════════════════════════════════════════════════════════

/// The backend's confidence word — "High", "Medium", "Low" — as a phrase.
///
/// Each level is its own string rather than an adjective interpolated into a
/// frame: Romanian agrees the adjective with the noun's gender, so "High" and
/// "confidence" cannot be translated separately and joined. The `default` keeps
/// the old interpolated wording for a level the backend has not sent before.
func snapConfidencePhrase(_ confidence: String) -> String {
    switch confidence.lowercased() {
    case "high":   return String(localized: "High confidence")
    case "medium": return String(localized: "Medium confidence")
    case "low":    return String(localized: "Low confidence")
    default:       return String(localized: "\(confidence) confidence")
    }
}

struct ConfidenceBadge: View {
    let confidence: String

    private var label: String { snapConfidencePhrase(confidence) }

    private var accentColor: Color {
        switch confidence.lowercased() {
        case "high":   return Color.snapSage
        case "medium": return Color.snapAmber
        default:       return Color.snapTerracotta
        }
    }

    /// Shape reinforces the level so it isn't carried by colour alone.
    private var indicator: String {
        switch confidence.lowercased() {
        case "high":   return "checkmark.circle.fill"
        case "medium": return "minus.circle.fill"
        default:       return "questionmark.circle.fill"
        }
    }

    var body: some View {
        Label {
            Text(label)
        } icon: {
            Image(systemName: indicator).snapSymbol(12, weight: .semibold)
        }
        .labelStyle(.titleAndIcon)
        .font(.snapLabel)
        .foregroundStyle(Color.snapEspresso)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(accentColor.opacity(0.18))
        .clipShape(Capsule())
        .overlay(
            Capsule()
                .strokeBorder(accentColor, lineWidth: 1)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }
}

// ═══════════════════════════════════════════════════════════════════
// MARK: - Shimmer Effect
// ═══════════════════════════════════════════════════════════════════

struct ShimmerModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: CGFloat = -1

    func body(content: Content) -> some View {
        content
            .overlay(
                Group {
                    // Reduce Motion: a static wash instead of a travelling one.
                    //
                    // At `Color.white.opacity(0.18)` the claim that "the
                    // surface still reads as pending" was not true: the
                    // skeleton base is `snapBorder.opacity(0.6)` over the card,
                    // which composites to #F5F0EA in light mode, and a white
                    // wash on that is a 1.02:1 change — below the threshold of
                    // visible difference. 0.5 of the palette sweep is 3.06:1
                    // light and 4.27:1 dark, which clears the 3:1 that WCAG
                    // 1.4.11 asks of a meaningful non-text boundary. A
                    // placeholder whose job is to say "pending" has to be
                    // visible to say it.
                    if reduceMotion {
                        Color.snapShimmer.opacity(0.5)
                    } else {
                        GeometryReader { geo in
                            LinearGradient(
                                stops: [
                                    .init(color: .clear, location: 0),
                                    .init(color: Color.snapShimmer.opacity(0.45), location: 0.4),
                                    .init(color: Color.snapShimmer.opacity(0.65), location: 0.5),
                                    .init(color: Color.snapShimmer.opacity(0.45), location: 0.6),
                                    .init(color: .clear, location: 1),
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                            .frame(width: geo.size.width * 2)
                            .offset(x: phase * geo.size.width * 2)
                        }
                    }
                }
                .clipped()
            )
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 1.4).repeatForever(autoreverses: false)) {
                    phase = 1
                }
            }
    }
}

extension View {
    func shimmering() -> some View { modifier(ShimmerModifier()) }

    /// Sizes an SF Symbol so it scales with Dynamic Type.
    ///
    /// `.font(.system(size:))` pins a symbol at a fixed point size, so it stays
    /// small while surrounding text grows — the icon ends up visually detached
    /// from its label. `@ScaledMetric` tracks the text style *and* honours
    /// per-view `dynamicTypeSize` clamps.
    func snapSymbol(
        _ size: CGFloat,
        weight: Font.Weight = .regular,
        relativeTo style: Font.TextStyle = .body
    ) -> some View {
        modifier(ScaledSymbolModifier(size: size, weight: weight, style: style))
    }

    /// Minimum 44×44pt hit target (Apple HIG). Expands the tappable area
    /// without changing the visual size.
    func snapHitTarget(_ minimum: CGFloat = 44) -> some View {
        frame(minWidth: minimum, minHeight: minimum)
            .contentShape(Rectangle())
    }

    /// The card a zoom transition grows out of (iOS 18+). Pair with
    /// `snapZoomDestination` on the presented view, same id and namespace.
    @ViewBuilder
    func snapZoomSource<ID: Hashable>(id: ID, in namespace: Namespace.ID,
                                      cornerRadius: CGFloat = 24) -> some View {
        if #available(iOS 18, *) {
            matchedTransitionSource(id: id, in: namespace) { source in
                source.clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            }
        } else {
            self
        }
    }

    /// Presents this sheet or cover by zooming out of the matching
    /// `snapZoomSource`. Below iOS 18, and with Reduce Motion on, it keeps the
    /// standard slide.
    func snapZoomDestination<ID: Hashable>(id: ID, in namespace: Namespace.ID) -> some View {
        modifier(ZoomDestinationModifier(id: id, namespace: namespace))
    }

    /// Liquid Glass on iOS 26 for a control floating over content; below it,
    /// the `fallback` fill in the same shape, which is what these controls
    /// drew before glass existed.
    @ViewBuilder
    func snapGlass<S: Shape, F: ShapeStyle>(in shape: S, fallback: F,
                                           interactive: Bool = true) -> some View {
        if #available(iOS 26, *) {
            glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
        } else {
            background(fallback, in: shape)
        }
    }

    /// Eases a card in and out at the edges of a scroll view. Off under
    /// Reduce Motion.
    func snapScrollFade() -> some View {
        modifier(ScrollFadeModifier())
    }

    /// An SF Symbol bounce each time `value` changes (iOS 17+), skipped under
    /// Reduce Motion.
    func snapBounce<V: Equatable>(on value: V) -> some View {
        modifier(MotionAwareBounce(value: value))
    }

    /// Applies an animation unless Reduce Motion is enabled, in which case the
    /// state change still happens — just without the movement. Use this instead
    /// of `.animation(_:value:)` for anything decorative or continuous.
    func snapAnimation<V: Equatable>(_ animation: Animation?, value: V) -> some View {
        modifier(MotionAwareAnimation(animation: animation, value: value))
    }
}

private struct ScaledSymbolModifier: ViewModifier {
    @ScaledMetric private var scaledSize: CGFloat
    private let weight: Font.Weight

    init(size: CGFloat, weight: Font.Weight, style: Font.TextStyle) {
        _scaledSize = ScaledMetric(wrappedValue: size, relativeTo: style)
        self.weight = weight
    }

    func body(content: Content) -> some View {
        content.font(.system(size: scaledSize, weight: weight))
    }
}

private struct ZoomDestinationModifier<ID: Hashable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let id: ID
    let namespace: Namespace.ID

    func body(content: Content) -> some View {
        if #available(iOS 18, *) {
            if reduceMotion {
                content
            } else {
                content.navigationTransition(.zoom(sourceID: id, in: namespace))
            }
        } else {
            content
        }
    }
}

private struct ScrollFadeModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content.scrollTransition(.interactive, axis: .vertical) { view, phase in
                view
                    .opacity(phase.isIdentity ? 1 : 0.6)
                    .scaleEffect(phase.isIdentity ? 1 : 0.94)
            }
        }
    }
}

private struct MotionAwareBounce<V: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let value: V

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content.symbolEffect(.bounce, value: value)
        }
    }
}

private struct MotionAwareAnimation<V: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let animation: Animation?
    let value: V

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? nil : animation, value: value)
    }
}

// ═══════════════════════════════════════════════════════════════════
// MARK: - Tag  (the mascot)
// ═══════════════════════════════════════════════════════════════════

/// Tag: the app icon's price tag, come to life. The artwork is in
/// Assets.xcassets/Mascot, generated by marketing/mascot/export_app_assets.py.
///
/// Decorative wherever it appears, so it is hidden from VoiceOver and the
/// text beside it carries the meaning. Each image's Dark appearance is the
/// same drawing with a cream edge: the espresso outline disappears on the
/// dark ground and on the camera's charcoal scrim.
struct TagMascot: View {
    enum Mood: CaseIterable {
        case happy, joy, wow

        var assetName: String {
            switch self {
            case .happy: "TagHappy"
            case .joy: "TagJoy"
            case .wow: "TagWow"
            }
        }
    }

    static let blinkAssetName = "TagBlink"
    /// Width over height of the artwork (137.5 × 160 pt at design size).
    static let aspectRatio: CGFloat = 137.5 / 160

    var mood: Mood = .happy
    var height: CGFloat = 120

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Group {
            if reduceMotion {
                figure(asset: mood.assetName, lift: 0, squash: 0)
            } else {
                // 30 fps is plenty for a 0.8 Hz bob, at half the work of 60.
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
                    let t = context.date.timeIntervalSinceReferenceDate
                    let wave = CGFloat(sin(t * 2 * .pi * 0.8))
                    // Only the resting face blinks: the blink artwork carries
                    // the resting smile, and the other moods have their own mouths.
                    let blinking = mood == .happy && t.truncatingRemainder(dividingBy: 3.6) < 0.12
                    figure(asset: blinking ? Self.blinkAssetName : mood.assetName,
                           lift: max(0, wave) * height * 0.035,
                           squash: -wave * 0.02)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func figure(asset: String, lift: CGFloat, squash: CGFloat) -> some View {
        ZStack(alignment: .bottom) {
            // Ground shadow: stays on the floor and shrinks as Tag rises.
            // Light only; on the dark ground it would not show.
            if colorScheme == .light {
                Ellipse()
                    .fill(Color.snapEspresso.opacity(0.12))
                    .frame(width: height * 0.6 * (1 - 2 * lift / height), height: height * 0.07)
            }
            Image(asset)
                .resizable()
                .scaledToFit()
                .frame(width: height * Self.aspectRatio, height: height)
                .scaleEffect(x: 1 + squash, y: 1 - squash, anchor: .bottom)
                .offset(y: -lift - height * 0.02)
        }
        // Room for the highest point of the bob, so Tag never draws over the view above.
        .frame(width: height * Self.aspectRatio, height: height * 1.06, alignment: .bottom)
    }
}

// ═══════════════════════════════════════════════════════════════════
// MARK: - Analyzing Overlay  (Tag + rotating copy)
// ═══════════════════════════════════════════════════════════════════

struct AnalyzingOverlay: View {
    /// How much of the photo has gone, 0 to 1 (1.11), while it is still
    /// going; nil once it has, and wherever nothing reports it. On cellular
    /// in a shop the upload can be most of the wait, and a spinner said
    /// nothing about which part was slow.
    var uploadFraction: Double? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var messageIndex = 0
    @State private var opacity: Double = 1
    @State private var rotationTask: Task<Void, Never>?
    /// Past `slowAfter` with no answer: one line saying so, under the last
    /// message, which the rotation stops on.
    @State private var isSlow = false
    /// The rotation reaches "Almost there…" at about 6.6 s; a typical scan is
    /// 3–6 s. 12 s is well past both and well inside the 35 s request timeout.
    private let slowAfter: Duration = .seconds(12)
    @State private var slowTask: Task<Void, Never>?

    private let messages = [
        String(localized: "Reading the label…"),
        String(localized: "Analyzing the item…"),
        String(localized: "Estimating resale value…"),
        String(localized: "Almost there…"),
    ]
    /// Tag's face for each message above, in the same order.
    private let moods: [TagMascot.Mood] = [.happy, .wow, .happy, .joy]

    /// Past `slowAfter`: the connection, if the photo is still going, since
    /// then nothing else can be the reason.
    private var slowMessage: String {
        uploadFraction != nil
            ? String(localized: "Slow connection. Still sending your photo.")
            : String(localized: "Taking a bit longer than usual. Hang tight.")
    }

    var body: some View {
        ZStack {
            Color.snapCharcoal.opacity(0.72)
                .ignoresSafeArea()

            if !reduceMotion {
                ScanSweep()
                    .ignoresSafeArea()
                    .accessibilityHidden(true)
            }

            VStack(spacing: 20) {
                // Always the Dark artwork: the scrim is charcoal in both themes.
                TagMascot(mood: moods[messageIndex], height: 96)
                    .environment(\.colorScheme, .dark)

                Text(messages[messageIndex])
                    .font(.dmSans(17, weight: .medium))
                    .foregroundStyle(Color.snapOnCharcoal)
                    .opacity(opacity)
                    .animation(.easeInOut(duration: 0.35), value: opacity)

                Label("Photo captured — you can lower your phone", systemImage: "checkmark.circle.fill")
                    .symbolEffect(.pulse, isActive: !reduceMotion)
                    .font(.dmSans(13, weight: .medium))
                    // 0.8, not 0.7. This sits on `snapCharcoal.opacity(0.72)`
                    // over the *captured photo*, so the ground is only as dark
                    // as the scrim makes it: against a bright photo — a white
                    // shelf, a lit shop wall, the common case for a phone held
                    // over an item — the scrim composites to #5C5856 and cream
                    // at 0.7 measured 4.21:1, under the 4.5:1 that 13pt text
                    // needs. At 0.8 the worst case is 4.93:1.
                    //
                    // Raising the ink rather than deepening the scrim: the
                    // scrim is the whole overlay's look, and the failure is one
                    // caption. 0.88 on the scrim would also have worked and
                    // would have darkened a screen nothing was wrong with.
                    .foregroundStyle(Color.snapOnCharcoal.opacity(0.8))
                    .labelStyle(.titleAndIcon)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 24)

                if let uploadFraction {
                    VStack(spacing: 6) {
                        ProgressView(value: uploadFraction)
                            .tint(Color.snapOnCharcoal)
                            .frame(maxWidth: 200)
                        Text("Sending your photo… \(uploadFraction.formatted(.percent.precision(.fractionLength(0))))")
                            .font(.dmSans(13, weight: .medium))
                            .foregroundStyle(Color.snapOnCharcoal.opacity(0.8))
                            .monospacedDigit()
                    }
                    .transition(.opacity)
                }

                if isSlow {
                    Text(slowMessage)
                        .font(.dmSans(13, weight: .medium))
                        // Same ink and ground as the caption above, for the
                        // contrast reasons given there.
                        .foregroundStyle(Color.snapOnCharcoal.opacity(0.8))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 24)
                        .transition(.opacity)
                }
            }
            // Progress is conveyed by rotating copy; without a live region a
            // VoiceOver user gets silence for the whole 3–6s analysis.
            .accessibilityElement(children: .combine)
            .accessibilityLabel(isSlow
                ? slowMessage
                : String(localized:
                    "\(messages[messageIndex]) Photo captured — you can lower your phone."))
            .accessibilityAddTraits(.updatesFrequently)
        }
        .onAppear {
            rotationTask = Task { @MainActor in
                // Stops on the last message rather than wrapping: a slow scan
                // that cycled back to "Reading the label…" after "Almost
                // there…" read as a scan that had started over.
                while !Task.isCancelled, messageIndex < messages.count - 1 {
                    try? await Task.sleep(for: .seconds(1.8))
                    guard !Task.isCancelled else { return }
                    withAnimation { opacity = 0 }
                    try? await Task.sleep(for: .seconds(0.4))
                    guard !Task.isCancelled else { return }
                    messageIndex += 1
                    withAnimation { opacity = 1 }
                }
            }
            slowTask = Task { @MainActor in
                try? await Task.sleep(for: slowAfter)
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: 0.35)) { isSlow = true }
            }
        }
        .onDisappear {
            rotationTask?.cancel()
            slowTask?.cancel()
        }
    }
}

/// A soft band of light passing down the frozen photo while it is analysed.
/// Decorative: callers leave it out under Reduce Motion.
private struct ScanSweep: View {
    @State private var atBottom = false
    private let band: CGFloat = 180

    var body: some View {
        GeometryReader { geo in
            LinearGradient(
                colors: [.clear, Color.snapOnCharcoal.opacity(0.16), .clear],
                startPoint: .top, endPoint: .bottom)
                .frame(height: band)
                .offset(y: atBottom ? geo.size.height : -band)
        }
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: false)) {
                atBottom = true
            }
        }
    }
}

// ═══════════════════════════════════════════════════════════════════
// MARK: - Plan Card  (for paywall)
// ═══════════════════════════════════════════════════════════════════

struct PlanCard: View {
    let title: String
    let price: String
    let priceDetail: String
    let badge: String?
    let isSelected: Bool
    /// Whether StoreKit has returned this plan. Until it has, the card is a
    /// grey placeholder, and one that cannot be tapped: `.redacted` changes
    /// rendering and nothing else, so on its own the card's action still ran
    /// (see the paywall's plan cards). One input for both, so no caller can
    /// apply one without the other.
    let isLoaded: Bool
    /// What VoiceOver reads after the title, in place of the price and the
    /// detail line as drawn — "$39.99 a year, about $3.34 a month" rather
    /// than "$39.99 slash year, $3.34 slash month". Nil reads them as drawn.
    var spokenValue: String? = nil
    /// Side by side (false) or the price under the name (true), so a list of
    /// plans can choose once for all of them (see the paywall). Nil lets the
    /// card choose. The accessibility sizes always stack.
    var stacked: Bool? = nil
    let action: () -> Void

    /// The price goes under the plan's name when the row cannot hold both on
    /// single lines: always at the accessibility sizes, and otherwise when
    /// `ViewThatFits` finds the side-by-side row too wide — German at 320pt,
    /// where squeezing it broke "Monatlich" mid-word and split "3,34 €/" from
    /// "Monat". The name, price and badge are one line each there, so the
    /// row's ideal width is the real test of whether it fits.
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                // Radio indicator
                ZStack {
                    Circle()
                        .strokeBorder(isSelected ? Color.snapTerracotta : Color.snapControlBorder,
                                      lineWidth: 2)
                        .frame(width: 22, height: 22)
                    if isSelected {
                        Circle()
                            .fill(Color.snapTerracotta)
                            .frame(width: 12, height: 12)
                    }
                }

                if dynamicTypeSize.isAccessibilitySize {
                    content(stacked: true)
                } else if let stacked {
                    content(stacked: stacked)
                } else {
                    ViewThatFits(in: .horizontal) {
                        content(stacked: false)
                        content(stacked: true)
                    }
                }
            }
            .padding(16)
            .background(Color.snapCard)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.snapTerracotta : Color.snapControlBorder,
                        lineWidth: isSelected ? 2 : 1
                    )
            )
        }
        .buttonStyle(.plain)
        .snapAnimation(.spring(duration: 0.2), value: isSelected)
        // Radio semantics: one stop reading plan, price and detail, with
        // `.isSelected` carrying the state that the border colour shows.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(accessibilityValueText)
        .accessibilityHint(String(localized: "Selects the \(title.lowercased()) plan"))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .redacted(reason: isLoaded ? [] : .placeholder)
        .disabled(!isLoaded)
    }

    /// Guideline 3.1.2(c): the billed amount is the card's most prominent
    /// figure. The detail line under the name — the yearly plan's monthly
    /// equivalent among it — is smaller and grey, so it never reads as the
    /// charge.
    @ViewBuilder
    private func content(stacked: Bool) -> some View {
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                             : AnyLayout(HStackLayout(spacing: 14))
        let oneLine: Int? = stacked ? nil : 1
        layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.dmSans(15, weight: .semibold))
                    .foregroundStyle(Color.snapEspresso)
                    .lineLimit(oneLine)
                    .fixedSize(horizontal: false, vertical: true)
                Text(Self.unbroken(priceDetail, breakBeforeSlash: stacked))
                    .font(.snapCaption)
                    .foregroundStyle(Color.snapWarmGray)
                    .fixedSize(horizontal: false, vertical: true)
                    // Side by side, the detail may wrap ("Flexible, cancel
                    // anytime" takes two lines at 393pt) without forcing the
                    // card to stack: it asks for 110pt, not its one-line width,
                    // so the name, the price and the badge decide the fit.
                    .frame(idealWidth: stacked ? nil : 110, alignment: .leading)
            }

            if !stacked { Spacer(minLength: 8) }

            VStack(alignment: stacked ? .leading : .trailing, spacing: 2) {
                // Side by side: one line, guaranteed by the fit test above.
                // Stacked, at the largest sizes, it may go to a second line,
                // only before the slash ("4,99 €" / "/Monat"). Shrinking it
                // to one line instead drew the monthly price at 60% of the
                // yearly one, and capping its size put it under the grey
                // per-month line — either way not the most prominent figure.
                Text(Self.unbroken(price, breakBeforeSlash: stacked))
                    .font(.dmSans(17, weight: .bold))
                    .foregroundStyle(Color.snapEspresso)
                    .lineLimit(oneLine)
                    .fixedSize(horizontal: false, vertical: true)
                if let badge {
                    // One line side by side; stacked, at the largest sizes,
                    // between words — "1 WOCHE GRATIS TEST…" cut the offer off.
                    Text(badge)
                        .font(.dmSans(10, weight: .semibold))
                        .lineLimit(oneLine)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        // Not `snapEspresso`: it inverts to a light cream
                        // in dark mode while amber stays light, which put
                        // the "SAVE 33%" badge at 1.46:1 — the saving is
                        // the reason to pick the yearly plan, and it was
                        // functionally invisible to anyone in dark mode.
                        .foregroundStyle(Color.snapOnAmber)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.snapAmber)
                        // A capsule's ends cut into the corners of a wrapped
                        // badge, so a stacked one has plain rounded corners.
                        .clipShape(stacked ? AnyShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                           : AnyShape(Capsule()))
                }
            }
        }
        // Stacked, nothing else fills the row; the card still spans it.
        .frame(maxWidth: stacked ? .infinity : nil, alignment: .leading)
    }

    /// Never a break after a slash, which split "3,34 €/" from "Monat": a
    /// word joiner holds the period to it. Before it, a word joiner too, or
    /// with `breakBeforeSlash` a zero-width space, so a stacked price that
    /// outgrows its line goes on as "/Monat" under the amount. Drawn text
    /// only: the accessibility value is built from the plain strings.
    static func unbroken(_ text: String, breakBeforeSlash: Bool = false) -> String {
        text.replacingOccurrences(
            of: "/", with: (breakBeforeSlash ? "\u{200B}" : "\u{2060}") + "/\u{2060}")
    }

    /// The price and detail as drawn, or `spokenValue`; the badge after either.
    private var accessibilityValueText: String {
        guard let spokenValue else {
            return String(localized: "\(price). \(priceDetail)\(badge.map { ". \($0)" } ?? "")")
        }
        guard let badge else { return spokenValue }
        return String(localized: "\(spokenValue). \(badge)")
    }
}

// ═══════════════════════════════════════════════════════════════════
// MARK: - Scan History Card  (2-col grid)
// ═══════════════════════════════════════════════════════════════════

struct ScanHistoryCard: View {
    let result: ScanResult
    var width: CGFloat = 160
    @State private var thumbnail: UIImage?
    @State private var imageLoadAttempted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Thumbnail
            Group {
                if let img = thumbnail {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                } else if imageLoadAttempted {
                    Rectangle()
                        .fill(Color.snapBorder.opacity(0.6))
                } else {
                    Rectangle()
                        .fill(Color.snapBorder.opacity(0.6))
                        .shimmering()
                }
            }
            .frame(width: max(0, width - 24), height: 120)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(alignment: .topLeading) {
                if isSold { soldBadge.padding(6) }
            }
            .task(id: result.id) {
                guard let data = result.imageData else {
                    imageLoadAttempted = true
                    return
                }
                // `UIImage(data:)` alone left the decode to the first draw, on
                // the main thread inside `body` — see `decodedThumbnail`.
                thumbnail = await ScanAPIClient.decodedThumbnail(
                    from: data, side: max(width - 24, 120))
                imageLoadAttempted = true
            }

            Text(result.itemName)
                .font(.dmSans(13, weight: .medium))
                .foregroundStyle(Color.snapEspresso)
                .lineLimit(2)
                .frame(width: max(0, width - 24), alignment: .leading)

            if let soldFor {
                // Labelled: in another colour alone, a sale price beside the
                // estimates on the other cards said nothing about what it was.
                // On the price's line where it fits, else above it — "Verkocht
                // voor" and a four-figure price do not share 150 pt.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        soldForLabel
                        soldPriceText(soldFor)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        soldForLabel
                        soldPriceText(soldFor)
                    }
                }
                .frame(width: max(0, width - 24), alignment: .leading)
            } else {
                Text(result.formattedRange)
                    .font(.fraunces(16, weight: .bold))
                    .foregroundStyle(Color.snapSageText)
                    // The card is a fixed width computed for the default type
                    // size. "$120 - $180" at 16pt bold already fills most of it.
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        }
        .padding(12)
        .frame(width: max(0, width))
        .snapCard()
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(.isButton)
    }

    // My Finds shows sold finds beside held ones, and the card used to look
    // the same either way: the estimate, with nothing saying it had sold. So a
    // library of sold finds read as estimates the total above left out.

    private var isSold: Bool { result.status == .sold }

    /// The sale price in the currency it was typed in, in place of the
    /// estimate — it is what the find made. Nil when not sold or no price was
    /// entered (or one that cannot be money), and the estimate stays.
    private var soldFor: String? {
        guard isSold, let price = result.soldPrice, price.isFinite, price >= 0 else { return nil }
        return SaleCurrency.format(Decimal(price), code: SaleCurrency.of(result))
    }

    private var accessibilityLabel: String {
        if let soldFor {
            return String(localized: "\(result.itemName), sold for \(soldFor)",
                          comment: "VoiceOver label for a sold history card: item name, then its sale price.")
        }
        if isSold {
            return String(localized: "\(result.itemName), sold, estimated \(result.formattedRange)",
                          comment: "VoiceOver label for a sold history card with no sale price: item name, then its value range.")
        }
        return String(localized: "\(result.itemName), estimated \(result.formattedRange)")
    }

    private var soldForLabel: some View {
        Text("Sold for")
            .font(.snapCaption)
            .foregroundStyle(Color.snapWarmGray)
            .lineLimit(1)
            .fixedSize()
    }

    private func soldPriceText(_ price: String) -> some View {
        Text(price)
            .font(.fraunces(16, weight: .bold))
            .foregroundStyle(Color.snapTerracottaText)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }

    /// My Flips' status badge, on an opaque ground: here it sits on a photo.
    private var soldBadge: some View {
        HStack(spacing: 4) {
            Image(systemName: FlipStatus.sold.systemImage)
                .snapSymbol(11, weight: .semibold, relativeTo: .caption)
            Text(FlipStatus.sold.label)
                .font(.dmSans(12, weight: .semibold, relativeTo: .caption))
        }
        .foregroundStyle(Color.snapEspresso)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Color.snapCard)
        .clipShape(Capsule())
        // In the card's combined label already.
        .accessibilityHidden(true)
    }
}

// ═══════════════════════════════════════════════════════════════════
// MARK: - The result page's presentation
// ═══════════════════════════════════════════════════════════════════
//
// A find opens as a sheet. On iPhone Duo's inner display (iOS 27.1, 951 pt
// wide, regular width) iOS draws a sheet as a centred page with the tab
// dimmed either side, and `presentationSizing` is ignored on iPhone, so the
// page cannot be made wider. There the result opens as a full-screen cover
// instead; with the zoom transition it can still be dragged down to close.
//
// Unfolding with a sheet open moves the page into a cover, without animation,
// while the display is changing anyway. Left as a sheet, iOS slides it across
// and shrinks it to the centred page, which reads as a jump. The swap does
// not run the caller's onDismiss, since the page has not closed. Folding
// leaves a cover as it is: it fills the outer display, and swapping it back
// would only add a second hop. On every other iPhone the size class is
// compact and nothing changes.

extension View {
    func snapResultPresentation<Item: Identifiable, C: View>(
        item: Binding<Item?>, onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping (Item) -> C
    ) -> some View {
        modifier(ResultItemPresentation(item: item, onDismiss: onDismiss, page: content))
    }

    func snapResultPresentation<C: View>(
        isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping () -> C
    ) -> some View {
        modifier(ResultFlagPresentation(isPresented: isPresented, onDismiss: onDismiss, page: content))
    }
}

/// Whether a page opened now should fill the screen rather than be a sheet.
private func resultFillsScreen(_ sizeClass: UserInterfaceSizeClass?) -> Bool {
    UIDevice.current.userInterfaceIdiom == .phone && sizeClass == .regular
}

private struct ResultItemPresentation<Item: Identifiable, C: View>: ViewModifier {
    @Binding var item: Item?
    let onDismiss: (() -> Void)?
    let page: (Item) -> C

    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var full = false
    /// Set while a sheet is being swapped for a cover, so its dismissal is not
    /// reported as the page closing.
    @State private var swapping = false

    func body(content: Content) -> some View {
        content
            .sheet(item: Binding(get: { full ? nil : item }, set: { if !full { item = $0 } }),
                   onDismiss: { if swapping { swapping = false } else { onDismiss?() } }) { page($0) }
            .fullScreenCover(item: Binding(get: { full ? item : nil }, set: { if full { item = $0 } }),
                             onDismiss: onDismiss) { page($0) }
            .onChange(of: item?.id) { _, id in
                if id == nil { full = resultFillsScreen(sizeClass); swapping = false }
            }
            .onChange(of: sizeClass) { _, newClass in
                guard item != nil else { full = resultFillsScreen(newClass); return }
                if !full, resultFillsScreen(newClass) { swapToCover() }
            }
            .onAppear { full = resultFillsScreen(sizeClass) }
    }

    private func swapToCover() {
        swapping = true
        var t = Transaction(); t.disablesAnimations = true
        withTransaction(t) { full = true }
    }
}

private struct ResultFlagPresentation<C: View>: ViewModifier {
    @Binding var isPresented: Bool
    let onDismiss: (() -> Void)?
    let page: () -> C

    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var full = false
    @State private var swapping = false

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: Binding(get: { !full && isPresented }, set: { if !full { isPresented = $0 } }),
                   onDismiss: { if swapping { swapping = false } else { onDismiss?() } }) { page() }
            .fullScreenCover(isPresented: Binding(get: { full && isPresented }, set: { if full { isPresented = $0 } }),
                             onDismiss: onDismiss) { page() }
            .onChange(of: isPresented) { _, shown in
                if !shown { full = resultFillsScreen(sizeClass); swapping = false }
            }
            .onChange(of: sizeClass) { _, newClass in
                guard isPresented else { full = resultFillsScreen(newClass); return }
                if !full, resultFillsScreen(newClass) { swapToCover() }
            }
            .onAppear { full = resultFillsScreen(sizeClass) }
    }

    private func swapToCover() {
        swapping = true
        var t = Transaction(); t.disablesAnimations = true
        withTransaction(t) { full = true }
    }
}
