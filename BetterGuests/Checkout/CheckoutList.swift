import Foundation

enum CheckoutList {
    static let defaults = [
        "Pack your things. Check drawers, chargers and the shower.",
        "Close the windows and turn off the lights.",
        "Lock up and leave the keys where your host asked.",
    ]

    private static let maximumItems = 6
    private static let maximumLength = 90

    static func items(_ instructions: String) -> [String] {
        let lines = instructions
            .split(whereSeparator: \.isNewline)
            .map { $0.replacing(/^\s*(?:[-*•·]|\d+[.)])\s*/, with: "").trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let pieces = lines.count > 1 ? lines : sentences(lines.first ?? "")
        let items = pieces
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.count > 1 }
            .map { piece in
                piece.count > maximumLength
                    ? "\(piece.prefix(maximumLength - 1).trimmingCharacters(in: .whitespaces))…"
                    : piece
            }
        return items.isEmpty ? defaults : Array(items.prefix(maximumItems))
    }

    private static func sentences(_ text: String) -> [String] {
        var pieces: [String] = []
        var current = ""
        var endedSentence = false
        for character in text {
            if character.isWhitespace {
                if ".!?".contains(current.last ?? " ") { endedSentence = true }
                current.append(character)
            } else {
                if endedSentence && character.isUppercase {
                    pieces.append(current)
                    current = ""
                }
                endedSentence = false
                current.append(character)
            }
        }
        pieces.append(current)
        return pieces
    }
}
