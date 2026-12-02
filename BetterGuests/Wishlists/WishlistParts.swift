import BetterGuestsUI
import SwiftUI

struct WishlistCoverView: View {
    let photos: [URL]

    private static let collageGap: CGFloat = 2

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay { content }
            .clipShape(RoundedRectangle(cornerRadius: BGRadius.card, style: .continuous))
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var content: some View {
        if photos.count >= WishlistCover.collageMinimum {
            VStack(spacing: Self.collageGap) {
                HStack(spacing: Self.collageGap) { quarter(0); quarter(1) }
                HStack(spacing: Self.collageGap) { quarter(2); quarter(3) }
            }
        } else if let first = photos.first {
            BGCardPhotos([first], isPageable: false)
        } else {
            BGColor.sunken.overlay {
                Image(systemName: "bookmark")
                    .font(.system(size: 36, weight: .light))
                    .foregroundStyle(BGColor.ink3)
            }
        }
    }

    private func quarter(_ index: Int) -> some View {
        BGCardPhotos([photos[index]], isPageable: false)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct WishlistCaption: View {
    let name: String
    let count: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name)
                .font(BGFont.sans(16, weight: .semibold))
                .lineLimit(1)
            Text("\(count) saved")
                .font(BGFont.sans(14))
                .foregroundStyle(BGColor.ink2)
        }
        .foregroundStyle(BGColor.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct WishlistGridSkeleton: View {
    private static let columns = [GridItem(.flexible(), spacing: 16, alignment: .top), GridItem(.flexible(), spacing: 16, alignment: .top)]

    var body: some View {
        LazyVGrid(columns: Self.columns, spacing: 24) {
            ForEach(0..<4, id: \.self) { _ in
                BGSkeleton(height: nil, radius: BGRadius.card)
                    .aspectRatio(1, contentMode: .fit)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Loading wishlists"))
    }
}

struct WishlistSheetHeader: View {
    let title: String
    var back: (() -> Void)?
    let close: () -> Void

    var body: some View {
        ZStack {
            Text(title)
                .font(BGFont.sans(17, weight: .semibold))
                .foregroundStyle(BGColor.ink)
                .accessibilityAddTraits(.isHeader)
            HStack {
                if let back {
                    Button(action: back) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(BGColor.ink)
                            .frame(width: 44, height: 44)
                            .background(BGColor.sunken, in: Circle())
                    }
                    .buttonStyle(BGPressStyle())
                    .accessibilityLabel(Text("Back"))
                }
                Spacer()
                BGCloseButton(action: close)
            }
            .padding(.horizontal, 16)
        }
        .frame(height: 76)
    }
}

struct WishlistNoticeView: View {
    let notice: WishlistNotice
    let dismiss: () -> Void

    private static let thumb: CGFloat = 44
    private static let clearanceAboveTabBar: CGFloat = 96

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: BGRadius.card, style: .continuous)
        HStack(spacing: 12) {
            thumbnail
            Text(notice.message)
                .font(BGFont.sans(14, weight: .medium))
                .foregroundStyle(BGColor.ink)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let action = notice.action {
                BGButton(LocalizedStringKey(action.label), variant: .deny, size: .sm) {
                    dismiss()
                    action.run()
                }
            }
        }
        .padding(10)
        .background(BGColor.card, in: shape)
        .overlay(shape.strokeBorder(BGColor.hairline, lineWidth: 1))
        .shadow(color: .black.opacity(0.2), radius: 16, y: 8)
        .padding(.horizontal, 16)
        .padding(.bottom, Self.clearanceAboveTabBar)
        .accessibilityElement(children: .contain)
    }

    private var thumbnail: some View {
        Group {
            if let image = notice.image {
                BGCardPhotos([image], isPageable: false)
            } else {
                BGColor.sunken.overlay {
                    Image(systemName: "bookmark.fill").foregroundStyle(BGColor.ink2)
                }
            }
        }
        .frame(width: Self.thumb, height: Self.thumb)
        .clipShape(RoundedRectangle(cornerRadius: BGRadius.chip, style: .continuous))
        .overlay(alignment: .bottomTrailing) {
            if notice.showsCheck {
                Image(systemName: "checkmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(BGColor.ink)
                    .frame(width: 18, height: 18)
                    .background(BGColor.card, in: Circle())
                    .overlay(Circle().strokeBorder(BGColor.hairline, lineWidth: 1))
                    .offset(x: 4, y: 4)
            }
        }
        .accessibilityHidden(true)
    }
}
