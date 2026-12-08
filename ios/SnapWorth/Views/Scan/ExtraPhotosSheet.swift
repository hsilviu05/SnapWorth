import SwiftUI

// ═══════════════════════════════════════════════════════════════════
// MARK: - Extra photos tray (1.9.2)
// ═══════════════════════════════════════════════════════════════════

/// Between the shutter and the scan, when the Scan tab's Extra photos switch
/// is on: the front photo just taken, a slot for the label and one for a
/// flaw, both optional, and the button that values all of it in one scan.
///
/// Nothing is sent from here. `onFinish` hands the close-ups to the scan
/// screen, which scans exactly as it does a single photo — the same shutter
/// claim, the same allowance, the same result sheet. Cancel spends nothing.
struct ExtraPhotosSheet: View {
    let front: UIImage
    /// The close-ups to value with `front`, or nil when the user backed out.
    let onFinish: (ScanExtraPhotos?) -> Void

    @State private var extras = ScanExtraPhotos.none
    @State private var capturing: ExtraPhotoKind?
    /// Slots whose photo is still being sized for upload.
    @State private var preparing: Set<ExtraPhotoKind> = []
    @State private var finished = false

    /// One answer per tray: a double tap on Value it would otherwise start
    /// two paid scans.
    private func finish(_ result: ScanExtraPhotos?) {
        guard !finished else { return }
        finished = true
        onFinish(result)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Optional. A label photo helps pin down the exact model and size, and a flaw photo helps grade the condition.")
                        .font(.snapBody)
                        .foregroundStyle(Color.snapWarmGray)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(alignment: .top, spacing: 12) {
                        tile(title: String(localized: "Front", comment: "Extra photo slot: the item photo"),
                             image: front, systemImage: "camera")
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(String(localized: "Front photo, taken"))
                        ForEach(ExtraPhotoKind.allCases) { kind in
                            slot(kind)
                        }
                    }

                    PrimaryButton(title: extras.isEmpty ? "Value the front photo" : "Value all photos") {
                        finish(extras)
                    }
                    .disabled(!preparing.isEmpty)
                }
                .padding(20)
            }
            .background(Color.snapBackground.ignoresSafeArea())
            .navigationTitle("Add close-ups")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { finish(nil) }
                }
            }
        }
        .fullScreenCover(item: $capturing) { kind in
            TagCameraSheet(kind: kind) { image in
                capturing = nil
                guard let image else { return }
                preparing.insert(kind)
                // Sized for upload before it is drawn: a library pick arrives
                // as a lazy full-size image, and a thumbnail of it would
                // decode the whole thing on the main thread.
                Task {
                    extras[kind] = await ScanAPIClient.preparedForScan(image)
                    preparing.remove(kind)
                }
            }
        }
    }

    @ViewBuilder
    private func slot(_ kind: ExtraPhotoKind) -> some View {
        if let image = extras[kind] {
            tile(title: kind.title, image: image, systemImage: kind.systemImage)
                .overlay(alignment: .topTrailing) {
                    Button {
                        extras[kind] = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .snapSymbol(22)
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(Color.white, Color.black.opacity(0.55))
                    }
                    .snapHitTarget()
                    .padding(4)
                    .accessibilityLabel(kind.removeLabel)
                }
        } else {
            Button {
                capturing = kind
            } label: {
                tile(title: kind.title, image: nil, systemImage: kind.systemImage,
                     isLoading: preparing.contains(kind))
            }
            .buttonStyle(.plain)
            .disabled(preparing.contains(kind))
            .accessibilityLabel(kind.addLabel)
        }
    }

    private func tile(title: String, image: UIImage?, systemImage: String,
                      isLoading: Bool = false) -> some View {
        VStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(image == nil ? Color.snapCard : Color.snapBorder)
                .aspectRatio(3 / 4, contentMode: .fit)
                .overlay {
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                    } else if isLoading {
                        ProgressView()
                    } else {
                        Image(systemName: "plus")
                            .snapSymbol(22, weight: .medium)
                            .foregroundStyle(Color.snapTerracottaText)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay {
                    if image == nil {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.snapBorder, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    }
                }

            Label(title, systemImage: systemImage)
                .font(.snapCaption)
                .foregroundStyle(Color.snapEspresso)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }
}

/// The tray as a cover over the scan screen. A modifier of its own, like
/// `RackPresentation`, because `ScanView.body`'s chain is at the edge of what
/// the type checker finishes in time, and two more modifiers inline tipped it.
struct ExtraPhotosPresentation: ViewModifier {
    @Binding var isPresented: Bool
    let front: UIImage?
    let onFinish: (ScanExtraPhotos?) -> Void

    func body(content: Content) -> some View {
        content
            .fullScreenCover(isPresented: $isPresented) {
                if let front {
                    ExtraPhotosSheet(front: front, onFinish: onFinish)
                }
            }
            // Closed by something other than its own buttons — a deep link,
            // the Control Centre scan — the tray is a Cancel: the shutter
            // comes back and nothing is scanned.
            .onChange(of: isPresented) { _, open in
                if !open, front != nil { onFinish(nil) }
            }
    }
}

/// The Scan tab's Extra photos switch, beside "Type it instead". On, the
/// shutter opens `ExtraPhotosSheet` instead of scanning straight away; off,
/// a scan is one tap as it always was. Kept between launches, so someone who
/// always adds the label does not switch it on every time.
///
/// For a free user it is the way to the paywall, never a switch: the server
/// reads close-ups for Pro only, and a tray whose photos were dropped would
/// be asking for photos it then ignored.
struct ExtraPhotosToggle: View {
    @Binding var isOn: Bool
    let isPro: Bool
    let isDisabled: Bool
    let onLocked: () -> Void

    private var showsOn: Bool { isOn && isPro }

    var body: some View {
        Button {
            guard isPro else { return onLocked() }
            isOn.toggle()
            Haptics.selection()
        } label: {
            HStack(spacing: 6) {
                Label("Extra photos", systemImage: showsOn ? "checkmark.circle.fill" : "plus.square.on.square")
                    .font(.snapCaption.bold())
                if !isPro { EntryProBadge() }
            }
            .foregroundStyle(showsOn ? Color.snapOnAccent : Color.snapOnCharcoal)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(showsOn ? Color.snapTerracottaFill : Color.snapCameraScrim)
            .clipShape(Capsule())
        }
        .disabled(isDisabled)
        .snapHitTarget()
        .accessibilityAddTraits(isPro ? .isToggle : [])
        .accessibilityValue(isPro ? (showsOn ? String(localized: "On") : String(localized: "Off")) : "")
        .accessibilityHint(isPro
            ? String(localized: "When on, you can add a tag or label photo and a flaw photo before each scan")
            : String(localized: "A Pro feature. Opens subscription options."))
    }
}
