import SwiftUI

struct OnboardingView: View {
    @State private var vm = OnboardingViewModel()
    @State private var goal: UserGoal? = UserGoal.current()
    /// Both ways out are the consent page's buttons, so whichever is called,
    /// the AI consent has been given.
    var onFinish: () -> Void
    /// "Type it instead" on the last page (#408). The page ends on the camera,
    /// and someone with nothing in front of them to scan used to leave there
    /// without ever seeing a valuation.
    var onTypeIt: () -> Void

    var body: some View {
        ZStack {
            Color.snapBackground.ignoresSafeArea()

            VStack(spacing: 0) {
                pageDots
                    .frame(height: 44)
                    .padding(.top, 8)

                // Each page carries its own buttons, so the whole page moves
                // together and nothing under it changes height. There is no
                // Skip any more: it would save the one tap Next takes, and
                // the consent after it cannot be skipped.
                TabView(selection: $vm.currentPage) {
                    valuePage
                        .tag(OnboardingPage.value)
                    AIConsentView(
                        agreeTitle: "Agree and start scanning",
                        onAgree: {
                            Haptics.capture()
                            Analytics.shared.track(.onboardingCompleted(via: .finished))
                            onFinish()
                        },
                        onTypeIt: {
                            Analytics.shared.track(.onboardingCompleted(via: .typed))
                            onTypeIt()
                        }
                    )
                    .tag(OnboardingPage.consent)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .snapAnimation(.spring(duration: 0.4), value: vm.currentPage)
            }
        }
        // Onboarding is only ever presented while `hasCompletedOnboarding` is
        // false, so this appears once per install — which is what makes it the
        // denominator every later first-run number is read against.
        .onAppear { Analytics.shared.track(.onboardingStarted) }
    }

    private var pageDots: some View {
        HStack(spacing: 8) {
            ForEach(OnboardingPage.allCases) { page in
                Capsule()
                    .fill(page == vm.currentPage ? Color.snapTerracotta : Color.snapBorder)
                    .frame(width: page == vm.currentPage ? 24 : 8, height: 8)
                    .snapAnimation(.spring(duration: 0.3), value: vm.currentPage)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized:
            "Page \(vm.currentPage.rawValue + 1) of \(OnboardingPage.allCases.count)"))
    }

    private var valuePage: some View {
        VStack(spacing: 0) {
            ValueSlide(isActive: vm.currentPage == .value)

            goalPicker
                .padding(.horizontal, 20)
                .padding(.top, 20)

            PrimaryButton(title: "Next") { vm.advance() }
                .padding(.horizontal, 20)
                .padding(.top, 24)
                .padding(.bottom, 32)
        }
    }

    private var goalPicker: some View {
        VStack(spacing: 10) {
            Text("What brings you to SnapWorth?")
                .font(.snapLabel)
                .foregroundStyle(Color.snapWarmGray)
            HStack(spacing: 8) {
                ForEach(UserGoal.allCases) { option in
                    let selected = goal == option
                    Button {
                        Haptics.selection()
                        goal = option
                        option.save()
                        Analytics.shared.track(.onboardingGoalChosen(goal: option.rawValue))
                    } label: {
                        Text(option.label)
                            .font(.dmSans(14, weight: .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .foregroundStyle(selected ? Color.snapOnAccent : Color.snapEspresso)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .frame(maxWidth: .infinity)
                            .background(selected ? Color.snapTerracottaFill : Color.snapCard,
                                        in: Capsule())
                            .overlay(Capsule().strokeBorder(Color.snapBorder,
                                                            lineWidth: selected ? 0 : 1))
                    }
                    .buttonStyle(.plain)
                    .snapHitTarget()
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }
}

// MARK: - Value slide
private struct ValueSlide: View {
    let isActive: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // The first layout that fits wins. A short display used to cut the
        // body copy off mid-line under the full-size hero, with nothing to say
        // it scrolled. iPhone Duo's outer display (466 x 678 pt, iOS 27.1) is
        // the shortest: the page dots, the goal picker and the button
        // leave the slide about 300 pt, where even the 0.65 hero cut
        // the headline in half and hid the body. There the hero shrinks
        // further, then goes, because the copy is what the page is for.
        // Accessibility text sizes that fit none of these still scroll.
        GeometryReader { proxy in
            ViewThatFits(in: .vertical) {
                content(heroScale: 1)
                    .frame(minHeight: proxy.size.height)
                content(heroScale: 0.65)
                    .frame(minHeight: proxy.size.height)
                content(heroScale: 0.45)
                    .frame(minHeight: proxy.size.height)
                content(heroScale: 0)
                    .frame(minHeight: proxy.size.height)
                ScrollView(.vertical, showsIndicators: false) {
                    content(heroScale: 1)
                        .frame(minHeight: proxy.size.height)
                }
            }
        }
    }

    private func content(heroScale: CGFloat) -> some View {
        VStack(spacing: 32 * heroScale) {
            if heroScale > 0 {
                OnboardingHeroView()
                    .scaleEffect((isActive ? 1 : 0.94) * heroScale)
                    .frame(height: OnboardingHeroView.height * heroScale)
                    .opacity(isActive ? 1 : 0.55)
                    .animation(
                        reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.82),
                        value: isActive
                    )
            }

            VStack(spacing: 12) {
                Text("That $4 jacket?\nMight be $90.")
                    .font(.fraunces(30, weight: .bold, relativeTo: .title))
                    .foregroundStyle(Color.snapEspresso)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                Text("Point your camera at any thrift find and see its resale value in seconds — before you buy.")
                    .font(.snapBody)
                    .foregroundStyle(Color.snapWarmGray)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 28)
            // One VoiceOver stop per slide, read as a single sentence.
            .accessibilityElement(children: .combine)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, heroScale < 1 ? 12 : 24)
    }
}

// ═══════════════════════════════════════════════════════════════════
// MARK: - Hero illustration — a preview of the real product
// ═══════════════════════════════════════════════════════════════════

private struct OnboardingHeroView: View {
    static let height: CGFloat = 220

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var float = false

    var body: some View {
        ValueEstimateHero()
            // The hero is an *illustration of the UI*, not readable content —
            // like an image of text, it must not scale with Dynamic Type or it
            // overflows its own mock card. The real copy below scales freely.
            .dynamicTypeSize(...DynamicTypeSize.large)
            .frame(height: Self.height)
            // Decorative idle motion — skipped entirely under Reduce Motion.
            .offset(y: reduceMotion ? 0 : (float ? -6 : 6))
            .animation(
                reduceMotion ? nil : .easeInOut(duration: 2.6).repeatForever(autoreverses: true),
                value: float
            )
            .onAppear {
                guard !reduceMotion else { return }
                float = true
            }
            // The hero is a decorative preview of the copy below it; VoiceOver
            // should read the headline, not enumerate the mock card's contents.
            .accessibilityHidden(true)
    }
}

// A mock result card — mirrors the real ResultView value moment.
private struct ValueEstimateHero: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // "Photo" area
            ZStack {
                LinearGradient(
                    colors: [Color.snapSage.opacity(0.22), Color.snapSage.opacity(0.08)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
                Image(systemName: "tshirt.fill")
                    .snapSymbol(46, weight: .light)
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(Color.snapSage)
            }
            .frame(height: 108)

            VStack(alignment: .leading, spacing: 8) {
                Text("Vintage Wool Blazer")
                    .font(.dmSans(13, weight: .medium))
                    .foregroundStyle(Color.snapEspresso)

                Text("$45–$90")
                    .font(.fraunces(26, weight: .bold))
                    .foregroundStyle(Color.snapSageText)
                    .fixedSize()

                ConfidenceBadge(confidence: "High")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
        }
        .frame(width: 260)
        .background(Color.snapCard)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: Color.snapCardShadow.opacity(0.12), radius: 20, x: 0, y: 10)
        .rotationEffect(.degrees(-2))
    }
}
