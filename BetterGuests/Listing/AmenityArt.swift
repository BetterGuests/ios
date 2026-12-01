import SwiftUI
import UIKit

struct AmenityIcon: View {
    let label: String
    var size: CGFloat = 24

    var body: some View {
        Group {
            if let art = UIImage(named: assetName) {
                Image(uiImage: art.withRenderingMode(.alwaysTemplate)).resizable().scaledToFit()
            } else {
                Image(systemName: "checkmark").resizable().scaledToFit().fontWeight(.light).padding(size / 6)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var assetName: String {
        "amenity-" + label.trimmingCharacters(in: .whitespaces).lowercased().replacingOccurrences(of: " ", with: "_")
    }
}

struct AmenityHighlight: Identifiable {
    let id: String
    let label: String
    let pattern: String

    var image: String { "filter-\(id).webp" }

    private static let maximumShown = 3
    private static let all = [
        AmenityHighlight(id: "parking", label: "Free parking", pattern: "parking"),
        AmenityHighlight(id: "pets", label: "Pets allowed", pattern: "^pets allowed$"),
        AmenityHighlight(id: "wifi", label: "Fast wifi", pattern: "wifi"),
        AmenityHighlight(id: "pool", label: "Pool", pattern: "pool"),
    ]

    static func offered(by amenities: [String]) -> [AmenityHighlight] {
        let found = all.filter { option in
            amenities.contains {
                $0.range(of: option.pattern, options: [.regularExpression, .caseInsensitive]) != nil
            }
        }
        return Array(found.prefix(maximumShown))
    }
}
