import BetterGuestsUI
import SwiftUI

struct ConversationPeople: View {
    let conversation: Conversation
    let cover: URL?
    @Binding var isOpen: Bool
    let openStay: () -> Void
    let openPerson: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let faces: CGFloat = 44
    private static let closedStay: CGFloat = 40
    private static let closedPerson: CGFloat = 26
    private static let openSize: CGFloat = 44

    private var isHost: Bool { conversation.role == "host" }
    private var personLabel: String { isHost ? "Guest" : "Host" }
    private var stayLabel: String { isHost && conversation.stay != nil ? "Trip" : "Stay" }

    private var spread: Animation? {
        reduceMotion ? nil : .timingCurve(0.34, 1.4, 0.64, 1, duration: 0.42)
    }

    private var grow: Animation? {
        reduceMotion ? nil : .easeInOut(duration: 0.32)
    }

    var body: some View {
        if let cover {
            stacked(cover)
        } else {
            plain
        }
    }

    private func stacked(_ cover: URL) -> some View {
        VStack(spacing: 2) {
            ZStack(alignment: .topLeading) {
                stay(cover).zIndex(1)
                person.zIndex(2)
            }
            .frame(width: Self.faces, height: Self.faces, alignment: .topLeading)
            name.padding(.top, 8)
            title
        }
        .contentShape(Rectangle())
        .onTapGesture { isOpen.toggle() }
        .accessibilityElement(children: isOpen ? .contain : .ignore)
        .accessibilityLabel(Text("Show \(personLabel.lowercased()) and \(stayLabel.lowercased()) for \(conversation.counterpartyName)"))
        .accessibilityAddTraits(isOpen ? [] : .isButton)
        .accessibilityValue(Text(isOpen ? "Expanded" : "Collapsed"))
        .accessibilityAction { isOpen.toggle() }
    }

    private func stay(_ cover: URL) -> some View {
        let side = isOpen ? Self.openSize : Self.closedStay
        return AsyncImage(url: cover) { phase in
            if let image = phase.image {
                image.resizable().scaledToFill()
            } else {
                BGColor.sunken
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .animation(grow, value: isOpen)
        .overlay(alignment: .bottom) { tag(stayLabel) }
        .contentShape(Rectangle())
        .onTapGesture { isOpen ? openStay() : (isOpen = true) }
        .offset(x: isOpen ? -34 : 0)
        .animation(spread, value: isOpen)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(stayLabel): \(conversation.listingTitle)"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { openStay() }
        .accessibilityHidden(!isOpen)
    }

    private var person: some View {
        let side = isOpen ? Self.openSize : Self.closedPerson
        return avatar(side: side)
            .overlay { Circle().strokeBorder(BGColor.ground, lineWidth: 2).padding(-2) }
            .animation(grow, value: isOpen)
            .overlay(alignment: .bottom) { tag(personLabel) }
            .contentShape(Circle())
            .onTapGesture { isOpen ? openPerson() : (isOpen = true) }
            .offset(x: Self.faces - side + 6, y: Self.faces - side + 4)
            .offset(x: isOpen ? 30 : 0, y: isOpen ? -4 : 0)
            .animation(spread, value: isOpen)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("\(personLabel): \(conversation.counterpartyName)"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { openPerson() }
            .accessibilityHidden(!isOpen)
    }

    private func avatar(side: CGFloat) -> some View {
        BGAvatar(name: conversation.counterpartyName, url: conversation.avatarURL, size: .sm)
            .scaleEffect(side / Self.faces)
            .frame(width: side, height: side)
    }

    private func tag(_ text: String) -> some View {
        Text(text)
            .font(BGFont.sans(10, weight: .semibold))
            .tracking(0.2)
            .foregroundStyle(BGColor.ground)
            .padding(.horizontal, 7)
            .padding(.vertical, 1)
            .background(BGColor.ink, in: Capsule())
            .fixedSize()
            .offset(y: 6)
            .scaleEffect(isOpen ? 1 : 0.9)
            .offset(y: isOpen ? 0 : 4)
            .opacity(isOpen ? 1 : 0)
            .animation(
                reduceMotion ? nil : .timingCurve(0.34, 1.4, 0.64, 1, duration: 0.26).delay(isOpen ? 0.12 : 0),
                value: isOpen
            )
            .dynamicTypeSize(...DynamicTypeSize.large)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var plain: some View {
        VStack(spacing: 2) {
            Button(action: openPerson) {
                VStack(spacing: 2) {
                    avatar(side: Self.faces)
                    name.padding(.top, 4)
                }
            }
            .buttonStyle(BGPressStyle())
            Button(action: openStay) { title }
                .buttonStyle(BGPressStyle())
        }
    }

    private var name: some View {
        Text(conversation.counterpartyName)
            .font(BGFont.sans(18, weight: .semibold))
            .tracking(-0.36)
            .foregroundStyle(BGColor.ink)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    private var title: some View {
        Text(conversation.listingTitle)
            .font(BGFont.sans(13))
            .foregroundStyle(BGColor.ink2)
            .fixedSize(horizontal: false, vertical: true)
    }
}
