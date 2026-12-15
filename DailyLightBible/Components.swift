import SwiftUI

struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.line, lineWidth: 1))
    }
}

struct SectionTitle: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(.caption.weight(.semibold))
            .tracking(1.2)
            .foregroundStyle(Theme.gold)
    }
}

struct ProBadge: View {
    let isFree: Bool
    var body: some View {
        Text(isFree ? "FREE" : "PRO")
            .font(.caption2.weight(.bold))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(isFree ? Theme.goldSoft : Theme.deepBlue)
            .foregroundStyle(isFree ? Theme.gold : Theme.cream)
            .clipShape(Capsule())
    }
}

struct PrimaryButton: View {
    let title: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.body.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Theme.navy)
                .foregroundStyle(Theme.navyInk)
                .clipShape(RoundedRectangle(cornerRadius: 14))
        }
    }
}

struct Wordmark: View {
    var size: Double = 22
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "sunrise.fill")
                .foregroundStyle(Theme.gold)
            Text("Daily Light ")
                .font(.display(size))
                .foregroundStyle(Theme.ink)
            + Text("Bible")
                .font(.display(size))
                .italic()
                .foregroundStyle(Theme.gold)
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
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.gold)
        }
    }
}

/// Shareable verse image card (Pro). Rendered with ImageRenderer.
struct VerseCardView: View {
    let ref: VerseRef
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Image(systemName: "sunrise.fill")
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
    let streak: Int
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "flame.fill")
            Text("\(streak) day\(streak == 1 ? "" : "s")")
                .font(.subheadline.weight(.semibold))
        }
        .foregroundStyle(Theme.gold)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Theme.goldSoft)
        .clipShape(Capsule())
    }
}

/// One-time consumable tip for the developer. Unlocks nothing; shown in
/// More and on the paywall. Not a charitable donation — a thank-you to the
/// person who made the app.
struct BlessDeveloperCard: View {
    @EnvironmentObject var store: LightStore

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "gift.fill")
                        .foregroundStyle(Theme.gold)
                    Text("Bless the Developer")
                        .font(.headline)
                        .foregroundStyle(Theme.ink)
                }
                Text("Daily Light Bible is made by one developer. If this app blesses you, you can bless the developer back — God bless you.")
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
                         ? "Please wait…"
                         : "Bless the Developer · \(store.monetization.supportProduct?.displayPrice ?? "$9.99")")
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .foregroundStyle(Theme.gold)
                        .overlay(RoundedRectangle(cornerRadius: 14)
                            .stroke(Theme.gold, lineWidth: 1.5))
                }
                .disabled(store.monetization.isLoading)
                Text("One-time tip. It unlocks no features — Pro is separate above.")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            }
        }
    }
}
