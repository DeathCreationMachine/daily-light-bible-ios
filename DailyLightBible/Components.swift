import SwiftUI

struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line, lineWidth: 1))
    }
}

struct SectionTitle: View {
    @Environment(\.l10n) private var L
    let text: String
    var body: some View {
        HStack(spacing: 8) {
            Rectangle()
                .fill(Theme.gold)
                .frame(width: 16, height: 2)
            Text(L.t(text))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.ink)
        }
    }
}

struct ProBadge: View {
    @Environment(\.l10n) private var L
    let isFree: Bool
    var body: some View {
        Text(isFree ? L.t("Free") : L.t("Pro"))
            .font(.footnote.weight(.medium))
            .foregroundStyle(isFree ? Theme.muted : Theme.gold)
    }
}

struct PrimaryButton: View {
    @Environment(\.l10n) private var L
    let title: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(L.t(title))
                .font(.body.weight(.medium))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(Theme.navy)
                .foregroundStyle(Theme.navyInk)
                .clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }
}

struct Wordmark: View {
    var size: Double = 22
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "sunrise")
                .foregroundStyle(Theme.gold)
            Text("Daily Light Bible")
                .font(.display(size))
                .foregroundStyle(Theme.ink)
        }
    }
}

struct VerseTextView: View {
    let ref: VerseRef
    var size: Double = 20
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(BibleData.shared.verseText(ref))
                .font(.scripture(size))
                .lineSpacing(6)
                .foregroundStyle(Theme.ink)
            Text("\(BibleData.shared.refLabel(ref)) · \(BibleData.shared.translation)")
                .font(.footnote.weight(.medium))
                .foregroundStyle(Theme.muted)
        }
    }
}

/// Shareable verse image card (Pro). Rendered with ImageRenderer.
struct VerseCardView: View {
    let ref: VerseRef
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Image(systemName: "sunrise")
                .font(.title)
                .foregroundStyle(Color(hex: 0xD9B36A))
            Text(BibleData.shared.verseText(ref))
                .font(.scripture(26))
                .lineSpacing(8)
                .foregroundStyle(Theme.cream)
            Text(BibleData.shared.refLabel(ref))
                .font(.headline)
                .foregroundStyle(Color(hex: 0xD9B36A))
            Spacer()
            Text("Daily Light Bible")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.cream.opacity(0.7))
        }
        .padding(28)
        .frame(width: 360, height: 450, alignment: .leading)
        .background(Theme.deepBlue)
    }
}

@MainActor
func renderVerseImage(_ ref: VerseRef) -> URL? {
    let renderer = ImageRenderer(content: VerseCardView(ref: ref))
    renderer.scale = 3
    guard let image = renderer.uiImage, let data = image.pngData() else { return nil }
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("verse-\(ref.key).png")
    do {
        try data.write(to: url)
        return url
    } catch {
        return nil
    }
}

struct StreakPill: View {
    @Environment(\.l10n) private var L
    let streak: Int
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "sunrise")
            Text(L.f("%d day(s)", streak))
                .font(.footnote.weight(.medium))
        }
        .foregroundStyle(Theme.muted)
    }
}

/// One-time consumable tip for the developer. Unlocks nothing; shown in
/// More and on the paywall. Not a charitable donation — a thank-you to the
/// person who made the app.
struct BlessDeveloperCard: View {
    @Environment(\.l10n) private var L
    @EnvironmentObject var store: LightStore

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "gift")
                        .foregroundStyle(Theme.gold)
                    Text(L.t("Bless the Developer"))
                        .font(.headline)
                        .foregroundStyle(Theme.ink)
                }
                Text(L.t("Daily Light Bible is made by one developer. If this app blesses you, you can bless the developer back — God bless you."))
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                if let thanks = store.monetization.thankYouMessage {
                    Label(thanks, systemImage: "heart.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.success)
                }
                Button {
                    Task { await store.monetization.purchaseSupport() }
                } label: {
                    Text(store.monetization.isLoading
                         ? L.t("Please wait…")
                         : L.f("Bless the Developer · %@", store.monetization.supportProduct?.displayPrice ?? "$9.99"))
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .foregroundStyle(Theme.gold)
                        .overlay(RoundedRectangle(cornerRadius: 10)
                            .stroke(Theme.gold, lineWidth: 1.5))
                }
                .disabled(store.monetization.isLoading)
                Text(L.t("One-time tip. It unlocks no features — Pro is separate above."))
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            }
        }
    }
}
