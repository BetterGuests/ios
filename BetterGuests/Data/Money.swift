import Foundation

enum Money {
    static func format(cents: Int) -> String {
        let fraction = cents % 100 == 0 ? 0 : 2
        return (Decimal(cents) / 100).formatted(
            .currency(code: "USD")
                .locale(Locale(identifier: "en_US"))
                .precision(.fractionLength(fraction))
        )
    }

    static func wholeDollars(cents: Int) -> String {
        format(cents: ((cents + 50) / 100) * 100)
    }
}
