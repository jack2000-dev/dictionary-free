import Foundation

enum KeyNormalizer {
    /// The search key for `text`. `data/build.py` has the same function, and the two must match exactly.
    static func key(_ text: String) -> String {
        var key = String.UnicodeScalarView()
        for scalar in text.decomposedStringWithCompatibilityMapping.unicodeScalars {
            if scalar == "\u{2019}" {
                key.append("'")
            } else if scalar.isASCII || scalar.properties.canonicalCombiningClass == .notReordered {
                key.append(contentsOf: scalar.properties.lowercaseMapping.unicodeScalars)
            }
        }
        return String(key)
    }
}
