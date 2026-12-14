/*
 Copyright 2026 Adobe. All rights reserved.
 This file is licensed to you under the Apache License, Version 2.0 (the "License");
 you may not use this file except in compliance with the License. You may obtain a copy
 of the License at http://www.apache.org/licenses/LICENSE-2.0

 Unless required by applicable law or agreed to in writing, software distributed under
 the License is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR REPRESENTATIONS
 OF ANY KIND, either express or implied. See the License for the specific language
 governing permissions and limitations under the License.
 */

import Foundation
import SwiftUI

enum FnbThemeValue {
    static func dimension(_ value: String?, fallback: CGFloat, range: ClosedRange<CGFloat> = 0...1000) -> CGFloat {
        guard var text = value?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else { return fallback }
        if text.hasSuffix("px") || text.hasSuffix("dp") { text = String(text.dropLast(2)) }
        guard let number = Double(text.trimmingCharacters(in: .whitespacesAndNewlines)),
              number.isFinite, range.contains(CGFloat(number)) else { return fallback }
        return CGFloat(number)
    }

    static func color(_ value: String?) -> Color? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else { return nil }
        if value == "transparent" { return Color.clear }
        if value.hasPrefix("#") {
            var hex = String(value.dropFirst())
            if hex.count == 3 || hex.count == 4 {
                hex = hex.map { "\($0)\($0)" }.joined()
            }
            guard hex.count == 6 || hex.count == 8, let number = UInt64(hex, radix: 16) else { return nil }
            let red = Double((number >> (hex.count == 8 ? 24 : 16)) & 255) / 255
            let green = Double((number >> (hex.count == 8 ? 16 : 8)) & 255) / 255
            let blue = Double((number >> (hex.count == 8 ? 8 : 0)) & 255) / 255
            let alpha = hex.count == 8 ? Double(number & 255) / 255 : 1
            return Color(red: red, green: green, blue: blue, opacity: alpha)
        }
        guard value.hasSuffix(")"),
              value.hasPrefix("rgb(") || value.hasPrefix("rgba("),
              let opening = value.firstIndex(of: "(") else { return nil }
        let parts = value[value.index(after: opening)..<value.index(before: value.endIndex)]
            .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == (value.hasPrefix("rgba(") ? 4 : 3),
              let red = Double(parts[0]), let green = Double(parts[1]), let blue = Double(parts[2]),
              [red, green, blue].allSatisfy({ $0.isFinite && (0...255).contains($0) }) else { return nil }
        let alpha = parts.count == 4 ? Double(parts[3]) : 1
        guard let alpha, alpha.isFinite, (0...1).contains(alpha) else { return nil }
        return Color(red: red / 255, green: green / 255, blue: blue / 255, opacity: alpha)
    }
}
