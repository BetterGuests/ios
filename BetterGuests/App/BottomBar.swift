import BetterGuestsUI
import SwiftUI

struct BottomBar: View {
    let tabs: [AppTab]
    @Binding var selection: AppTab

    @Namespace private var pill
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let radius: CGFloat = 18
    private static let padding: CGFloat = 2

    var body: some View {
        HStack(spacing: 0) {
            ForEach(tabs) { tab in item(tab) }
        }
        .padding(Self.padding)
        .background(.ultraThinMaterial, in: shape)
        .background(BGColor.glass, in: shape)
        .overlay { shape.strokeBorder(BGColor.glassEdge, lineWidth: 1) }
        .shadow(color: .black.opacity(0.14), radius: 15, y: 8)
        .frame(maxWidth: 480)
        .padding(.horizontal, 12)
        .padding(.bottom, 4)
        .animation(reduceMotion ? nil : BGMotion.card, value: selection)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Main"))
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Self.radius, style: .continuous)
    }

    private func item(_ tab: AppTab) -> some View {
        let isSelected = tab == selection
        return Button {
            selection = tab
        } label: {
            VStack(spacing: 2) {
                Image(systemName: tab.symbol)
                    .font(.system(size: 17))
                    .frame(height: 20)
                Text(tab.label)
                    .font(BGFont.sans(13, weight: .medium))
                    .lineLimit(1)
                    .frame(height: 20)
            }
            .foregroundStyle(isSelected ? BGColor.onPrimary : BGColor.ink)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: Self.radius - Self.padding, style: .continuous)
                        .fill(BGColor.primary)
                        .matchedGeometryEffect(id: "pill", in: pill)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
