import BetterGuestsUI
import SwiftUI

struct GuestCounts: Equatable, Sendable {
    var adults = 0
    var children = 0
    var infants = 0
    var pets = 0

    var seated: Int { adults + children }

    var summary: String {
        var parts: [String] = []
        if seated > 0 { parts.append(Self.plural(seated, "guest")) }
        if infants > 0 { parts.append(Self.plural(infants, "infant")) }
        if pets > 0 { parts.append(Self.plural(pets, "pet")) }
        return parts.joined(separator: ", ")
    }

    private static func plural(_ count: Int, _ word: String) -> String {
        "\(count) \(word)\(count == 1 ? "" : "s")"
    }
}

struct GuestStepper: View {
    @Binding var guests: GuestCounts
    var maximum = 16
    var minimumAdults = 0
    var petsAllowed = true

    var body: some View {
        VStack(spacing: 0) {
            row("Adults", hint: "13 or older", value: $guests.adults, minimum: minimumAdults, canAdd: guests.seated < maximum, divider: false)
            row("Children", hint: "2 to 12", value: $guests.children, minimum: 0, canAdd: guests.seated < maximum)
            row("Infants", hint: "Under 2", value: $guests.infants, minimum: 0, canAdd: guests.infants < 5)
            row("Pets", hint: "Service animals welcome", value: $guests.pets, minimum: 0, canAdd: petsAllowed && guests.pets < 5)
        }
    }

    private func row(
        _ title: String,
        hint: String,
        value: Binding<Int>,
        minimum: Int,
        canAdd: Bool,
        divider: Bool = true
    ) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(BGFont.sans(15, weight: .medium)).foregroundStyle(BGColor.ink)
                Text(hint).font(BGFont.sans(13)).foregroundStyle(BGColor.ink2)
            }
            Spacer()
            round("minus", label: "Fewer \(title.lowercased())", enabled: value.wrappedValue > minimum) {
                value.wrappedValue -= 1
            }
            Text("\(value.wrappedValue)")
                .font(BGFont.sans(15))
                .monospacedDigit()
                .foregroundStyle(BGColor.ink)
                .frame(minWidth: 24)
            round("plus", label: "More \(title.lowercased())", enabled: canAdd) {
                value.wrappedValue += 1
            }
        }
        .padding(.vertical, 12)
        .overlay(alignment: .top) {
            if divider { BGColor.hairline.frame(height: 1) }
        }
    }

    private func round(_ symbol: String, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        StepperButton(symbol: symbol, label: label, enabled: enabled, action: action)
    }
}

struct StepperButton: View {
    let symbol: String
    let label: String
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(BGColor.ink)
                .frame(width: 36, height: 36)
                .overlay { Circle().strokeBorder(BGColor.secondaryBorder, lineWidth: 1) }
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(BGPressStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.3)
        .accessibilityLabel(Text(label))
    }
}
