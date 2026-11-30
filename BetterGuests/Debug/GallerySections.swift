#if DEBUG
import BetterGuestsUI
import SwiftUI

private enum SampleData {
    static let photos = ["sample-hero", "sample-host"].compactMap {
        Bundle.main.url(forResource: $0, withExtension: "jpg")
    }
}

struct ButtonsSection: View {
    var body: some View {
        VStack(spacing: 12) {
            BGButton("Request to book", fullWidth: true) {}
            BGButton("Message host", variant: .secondary, fullWidth: true) {}
            BGButton("Cancel booking", variant: .danger, fullWidth: true) {}
            BGButton("Remove listing", variant: .dangerSoft, fullWidth: true) {}
            HStack {
                BGButton("Deny", variant: .deny, size: .md) {}
                BGButton("Dark", variant: .dark, size: .md) {}
                BGButton("Back", variant: .ghost, size: .md) {}
                BGButton("Policy", variant: .link, size: .md) {}
            }
            HStack {
                BGButton("Save", variant: .secondary, size: .md, systemImage: "bookmark") {}
                BGButton("Booking…", size: .md, isLoading: true) {}
                BGButton("Off", size: .sm) {}.disabled(true)
            }
        }
    }
}

struct FieldsSection: View {
    @State private var email = "maya@example.com"
    @State private var password = ""
    @State private var code = "SUMMER20"

    var body: some View {
        VStack(spacing: BGSpace.control) {
            BGTextField("Email", text: $email, helper: "We send your booking confirmation here.")
            BGTextField("Password", text: $password, isSecure: true)
            BGTextField("Promo code", text: $code, error: "That code expired on Oct 31.")
        }
    }
}

struct SelectionSection: View {
    @State private var tab = "upcoming"
    @State private var instantBook = true
    @State private var petsAllowed = false
    @State private var agreed = true

    var body: some View {
        VStack(alignment: .leading, spacing: BGSpace.control) {
            BGSegmented(
                "Trips",
                options: [
                    BGSegmentOption("upcoming", label: "Upcoming", count: 2),
                    BGSegmentOption("past", label: "Past"),
                    BGSegmentOption("cancelled", label: "Cancelled", isDisabled: true),
                ],
                selection: $tab
            )
            VStack(spacing: 0) {
                BGToggle("Instant book", sub: "Guests book without asking", isOn: $instantBook)
                BGToggle("Pets allowed", isOn: $petsAllowed)
            }
            BGCheckbox(isChecked: $agreed) {
                Text("I agree to the house rules and the cancellation policy.")
            }
            HStack(spacing: BGSpace.control) {
                BGCheckMark(isChecked: false)
                BGCheckMark(isChecked: true)
                BGCloseButton {}
                BGCloseButton(tone: .bare) {}
                BGCloseButton(size: .sm) {}
            }
        }
    }
}

struct NavigationSection: View {
    var body: some View {
        VStack(spacing: BGSpace.control) {
            BGTopBar("Your trip", onBack: {}, actionLabel: "Share", onAction: {})
            BGTopBar("New listing", onBack: {}, isClose: true)
            HStack(spacing: BGSpace.control) {
                BGAvatar(name: "Maya", size: .sm)
                BGAvatar(name: "Jordan")
                BGAvatar(name: "Priya", size: .lg)
            }
            BGDivider()
            BGDivider("or")
        }
    }
}

struct RowsSection: View {
    var body: some View {
        VStack(spacing: BGSpace.control) {
            VStack(spacing: 0) {
                BGRow("Check-in", sub: "After 3:00 PM", action: {}) {
                    Image(systemName: "key")
                }
                BGRow("Cash back", value: "$150", tone: .green)
                BGRow("Total", value: "$1,480", tone: .serif)
            }
            BGBanner(title: "Free cancellation", message: "Until 3:00 PM on Dec 4.")
            BGBanner(.success, message: "Your ID is verified.")
            BGBanner(.error, title: "Payment failed", message: "Try another card.")
        }
    }
}

struct ListingsSection: View {
    @State private var isSaved = false

    var body: some View {
        BGListingCard(
            title: "Emerald Escape",
            images: SampleData.photos,
            meta: "West Sedona · 3 beds",
            rating: 5.0,
            reviewCount: 128,
            price: "$386",
            was: "$465",
            saving: "17% off",
            isVerified: true,
            isFavorite: isSaved,
            onFavoriteToggle: { isSaved.toggle() }
        ) {}
    }
}

struct StaysSection: View {
    @State private var saved: Set<Int> = [1]

    private let stays = ["Emerald Escape", "Quiet loft", "Red Rock cabin", "Casita on the creek"]

    var body: some View {
        BGStayRow("Stays in Sedona", gutter: GallerySection.gutter, onSeeAll: {}) {
            ForEach(Array(stays.enumerated()), id: \.offset) { index, title in
                BGStayTile(
                    title: title,
                    images: Array(SampleData.photos.dropFirst(index % 2)),
                    meta: "3 beds",
                    price: "$212",
                    saving: index == 0 ? "Earn back $100" : nil,
                    rating: 4.9,
                    reviewCount: index == 3 ? 0 : 41,
                    isNew: index == 3,
                    isFavorite: saved.contains(index),
                    onFavoriteToggle: { saved.formSymmetricDifference([index]) }
                ) {}
            }
        }
    }
}

struct AccountSection: View {
    @State private var code = "4821"

    var body: some View {
        VStack(spacing: BGSpace.control) {
            ForEach(BGProvider.allCases, id: \.self) { provider in
                BGSocialButton(provider) {}
            }
            BGOtpInput(code: $code)
            BGOtpInput(code: .constant("123456"), error: "That code is not right.")
        }
    }
}

struct TasksSection: View {
    @State private var rain = 0
    @State private var confetti = 0

    var body: some View {
        VStack(spacing: BGSpace.control) {
            VStack(spacing: 0) {
                BGTaskRow("Run the dishwasher", amount: "$17", percent: "33%", action: {})
                BGTaskRow("Empty the fridge", amount: "$17", status: .checking)
                BGTaskRow("Wipe the counters", amount: "$16", status: .approved)
                BGTaskRow("Strip the beds", amount: "$25", status: .rejected, note: "Only partly done")
                BGTaskRow("Take out the trash", amount: "$25", status: .off)
            }
            BGBrandLoader()
            BGButton("Money rain", variant: .secondary, size: .md, fullWidth: true) { rain += 1 }
            BGButton("Confetti", variant: .secondary, size: .md, fullWidth: true) { confetti += 1 }
        }
        .celebration(.moneyRain, trigger: rain)
        .celebration(.confetti, trigger: confetti)
    }
}
#endif
