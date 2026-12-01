import BetterGuestsUI
import SwiftUI

struct BedroomRow: View {
    let rooms: [Bedroom]
    let open: (Bedroom) -> Void

    private static let gutter: CGFloat = 16
    private static let width: CGFloat = 200

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 12) {
                ForEach(rooms) { room in
                    Button { open(room) } label: {
                        VStack(alignment: .leading, spacing: 16) {
                            Image(systemName: "bed.double").font(.system(size: 22, weight: .light))
                            Text(room.name).font(BGFont.sans(16, weight: .medium))
                        }
                        .padding(BGSpace.control)
                        .frame(width: Self.width, alignment: .leading)
                        .overlay {
                            RoundedRectangle(cornerRadius: BGRadius.card, style: .continuous)
                                .strokeBorder(BGColor.secondaryBorder, lineWidth: 1)
                        }
                        .contentShape(RoundedRectangle(cornerRadius: BGRadius.card, style: .continuous))
                    }
                    .buttonStyle(BGPressStyle())
                    .accessibilityLabel(Text("\(room.name). View photos"))
                }
            }
        }
        .contentMargins(.horizontal, Self.gutter, for: .scrollContent)
        .scrollIndicators(.hidden)
        .padding(.horizontal, -Self.gutter)
    }
}
