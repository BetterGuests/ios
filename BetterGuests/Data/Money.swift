import Foundation

enum Money {
    static func format(cents: Int) -> String {
        format(cents: cents, currency: "USD", fractionLength: cents % 100 == 0 ? 0 : 2)
    }

    static func exact(cents: Int, currency: String) -> String {
        format(cents: cents, currency: currency, fractionLength: 2)
    }

    static func wholeDollars(cents: Int) -> String {
        format(cents: ((cents + 50) / 100) * 100)
    }

    private static func format(cents: Int, currency: String, fractionLength: Int) -> String {
        (Decimal(cents) / 100).formatted(
            .currency(code: currency.uppercased())
                .locale(Locale(identifier: "en_US"))
                .precision(.fractionLength(fractionLength))
        )
    }
}
