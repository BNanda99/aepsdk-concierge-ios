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

struct FnbLine: Codable, Identifiable {
    let id: String
    let name: String
    var quantity: Int
    let locationId: String
    let note: String?
    let selectedModifiers: [FnbModifierSelection]
    var unitCents: Int?

    var identity: String {
        id + "|" + selectedModifiers.map {
            "\($0.groupId):\($0.modifiers.sorted().joined(separator: ","))"
        }.sorted().joined(separator: ";") + "|" + (note ?? "")
    }

    /// Copy whose note is normalized with `FnbNote.sanitize`, so equal notes merge and blank notes drop.
    var sanitized: FnbLine {
        FnbLine(id: id, name: name, quantity: quantity, locationId: locationId,
                note: FnbNote.sanitize(note), selectedModifiers: selectedModifiers, unitCents: unitCents)
    }
}

/// Free-text kitchen notes (`products[].note` and the order-level `note`).
enum FnbNote {
    static let maxLength = 140

    private static let bidiControls: Set<UInt32> = [0x061C, 0x200E, 0x200F, 0x202A, 0x202B, 0x202C,
                                                    0x202D, 0x202E, 0x2066, 0x2067, 0x2068, 0x2069]

    /// Drops control and bidi-override characters, collapses whitespace, trims, and clamps to
    /// `maxLength` UTF-16 units on a character boundary (no ellipsis). Returns nil when blank.
    static func sanitize(_ value: String?, maxLength: Int = FnbNote.maxLength) -> String? {
        guard let value, !value.isEmpty else { return nil }
        var scalars = String.UnicodeScalarView()
        var pendingSpace = false
        for scalar in value.unicodeScalars.prefix(4_096) {
            if CharacterSet.whitespacesAndNewlines.contains(scalar) {
                pendingSpace = !scalars.isEmpty
            } else if scalar.properties.generalCategory == .control || bidiControls.contains(scalar.value) {
                continue
            } else {
                if pendingSpace { scalars.append(" ") }
                pendingSpace = false
                scalars.append(scalar)
            }
        }
        let clamped = clamp(String(scalars), maxLength: maxLength)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return clamped.isEmpty ? nil : clamped
    }

    /// Longest prefix of whole characters whose UTF-16 length fits `maxLength`; never splits an emoji.
    static func clamp(_ value: String, maxLength: Int = FnbNote.maxLength) -> String {
        let limit = Swift.min(Swift.max(maxLength, 0), FnbNote.maxLength)
        guard value.utf16.count > limit else { return value }
        var used = 0
        var end = value.startIndex
        for index in value.indices {
            let width = value[index].utf16.count
            guard used + width <= limit else { break }
            used += width
            end = value.index(after: index)
        }
        return String(value[..<end])
    }
}

struct FnbModifierSelection: Codable {
    let groupId: String
    let isMultiSelect: Bool
    /// Selected option IDs.
    let modifiers: [String]
    /// The menu's available IDs, retained locally to validate saved selections.
    var options: [String]?
}
