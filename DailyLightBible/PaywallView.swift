import StoreKit
import SwiftUI

struct PaywallView: View {
    @EnvironmentObject var store: LightStore
    @Environment(\.dismiss) var dismiss
    @State private var selectedYearly = true

    private var monetization: Monetization { store.monetization }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Wordmark()
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.title2)
                            .foregroundStyle(Theme.muted)
                    }
                }
                Text("Daily Light Bible Pro")
                    .font(.display(30))
                    .foregroundStyle(Theme.ink)
                Text("The full prayer, meditation, sleep story, and course library — plus every reading plan, the human-voice Audio Bible, all worship playlists, unlimited notes and highlights, and verse image sharing.")
                    .foregroundStyle(Theme.muted)

                VStack(alignment: .leading, spacing: 12) {
                    benefit("Full guided prayer & meditation library")
                    benefit("Sleep stories and calming meditations")
                    benefit("All reading plans and short courses")
                    benefit("Human-voice Audio Bible — real narration, not a robot")
                    benefit("All worship playlists — historic hymn recordings")
                    benefit("Unlimited notes and highlights")
                    benefit("Verse image sharing")
                }

                Text("Before you subscribe, honestly: the Audio Bible is a real human voice. Devotionals and guided prayer, meditation, and sleep sessions are read by your device's voice, not a human recording.")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)

                planRow(yearly: true,
                        title: "Yearly",
                        price: monetization.yearly?.displayPrice ?? "$39.99",
                        detail: "per year · about $3.33/month")
                planRow(yearly: false,
                        title: "Monthly",
                        price: monetization.monthly?.displayPrice ?? "$5.99",
                        detail: "per month")

                PrimaryButton(title: monetization.isLoading ? "Please wait…" : "Start 3-day free trial") {
                    Task {
                        if let product = selectedYearly ? monetization.yearly : monetization.monthly {
                            await monetization.purchase(product)
                            if monetization.isPro { dismiss() }
                        } else {
                            monetization.errorMessage = "Subscriptions are not available yet. Please try again later."
                        }
                    }
                }
                .disabled(monetization.isLoading)

                Text("3 days free, then \(selectedYearly ? (monetization.yearly?.displayPrice ?? "$39.99") + "/year" : (monetization.monthly?.displayPrice ?? "$5.99") + "/month") unless cancelled. Payment is charged to your Apple ID when the trial ends. The subscription renews automatically unless cancelled at least 24 hours before the end of the current period. Manage or cancel anytime in Settings → Apple ID → Subscriptions.")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)

                HStack(spacing: 24) {
                    Button("Restore purchases") {
                        Task {
                            await monetization.restore()
                            if monetization.isPro { dismiss() }
                        }
                    }
                    Link("Privacy Policy", destination: URL(string: "https://deathcreationmachine.github.io/daily-light-bible/privacy.html")!)
                    Link("Terms", destination: URL(string: "https://deathcreationmachine.github.io/daily-light-bible/terms.html")!)
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.gold)

                BlessDeveloperCard()
            }
            .padding(24)
        }
        .background(Theme.bg)
        .alert("Daily Light Bible Pro",
               isPresented: Binding(get: { monetization.errorMessage != nil },
                                     set: { if !$0 { monetization.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(monetization.errorMessage ?? "")
        }
        .task { await monetization.loadProducts() }
    }

    private func benefit(_ text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle")
                .foregroundStyle(Theme.gold)
            Text(text).foregroundStyle(Theme.ink)
        }
    }

    private func planRow(yearly: Bool, title: String, price: String, detail: String) -> some View {
        Button { selectedYearly = yearly } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline).foregroundStyle(Theme.ink)
                    Text(detail).font(.footnote).foregroundStyle(Theme.muted)
                }
                Spacer()
                Text(price).font(.display(20)).foregroundStyle(Theme.ink)
                Image(systemName: selectedYearly == yearly ? "checkmark.circle" : "circle")
                    .foregroundStyle(Theme.gold)
            }
            .padding(16)
            .background(Theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12)
                .stroke(selectedYearly == yearly ? Theme.gold : Theme.line, lineWidth: selectedYearly == yearly ? 2 : 1))
        }
        .buttonStyle(.plain)
    }
}
