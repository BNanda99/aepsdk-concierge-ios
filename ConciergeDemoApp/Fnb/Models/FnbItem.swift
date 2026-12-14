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

struct FnbItem: Identifiable {
    let id: String
    let categoryId: String
    let category: String
    let name: String
    let detail: String
    let isAlcohol: Bool
    let cents: Int
    let originalCents: Int?
    let image: URL?
    let modifierGroups: [[String: Any]]
    let isAvailable: Bool
    let categoryOrder: Int
    let order: Int

    static func map(_ payload: Any?) -> [FnbItem] {
        let root = PayloadRead.object(payload)
        let values = PayloadRead.rows(root?["products"] ?? payload, limit: 2_000)
        var seen = Set<String>()
        var seenCategories = Set<String>()
        let mapped = values.enumerated().compactMap { position, entry -> (Int, FnbItem)? in
            let product = PayloadRead.object(entry["product"]) ?? entry
            let category = PayloadRead.object(entry["category"])
            let categoryName = PayloadRead.text(category?["title"] ?? category?["name"])
            let categoryId = PayloadRead.id(category?["id"] ?? entry["categoryId"])
            guard let id = PayloadRead.id(product["id"] ?? product["Id"]),
                  let categoryId, !categoryName.isEmpty,
                  PayloadRead.bool(entry["isVisible"]) != false,
                  PayloadRead.bool(entry["hideInMobile"] ?? entry["isMobileHidden"]) != true,
                  PayloadRead.bool(entry["isActive"]) != false,
                  PayloadRead.bool(product["isActive"]) != false,
                  PayloadRead.bool(product["isArchived"]) != true,
                  PayloadRead.bool(category?["isActive"]) != false, !seen.contains(id) else { return nil }
            if !seenCategories.contains(categoryId), seenCategories.count >= 50 { return nil }
            seenCategories.insert(categoryId)
            var unorderable = false
            var seenGroups = Set<String>()
            let groupPayload = product["modifierGroups"]
            let rawGroups = PayloadRead.rows(groupPayload, limit: 21)
            let groupCount = (groupPayload as? [Any])?.count ?? (groupPayload == nil ? 0 : 1)
            if groupCount > 20 || rawGroups.count != groupCount { unorderable = true }
            let groups = rawGroups.prefix(20).compactMap { group -> [String: Any]? in
                let minima = [group["minimumSelections"], group["minQuantity"]].compactMap { $0 }
                let maxima = [group["maximumSelections"], group["maxQuantity"]].compactMap { $0 }
                let parsedMinima = minima.compactMap { PayloadRead.int($0, maximum: 50) }
                let parsedMaxima = maxima.compactMap { PayloadRead.int($0, maximum: 50) }
                if parsedMinima.count != minima.count || parsedMaxima.count != maxima.count {
                    unorderable = true
                }
                let minimum = parsedMinima.max() ?? 0
                guard PayloadRead.bool(group["showPublic"]) != false else {
                    if minimum > 0 { unorderable = true }
                    return nil
                }
                let name = PayloadRead.text(group["title"] ?? group["name"])
                guard let groupId = PayloadRead.id(group["id"]), minimum == 0 || !name.isEmpty else {
                    unorderable = true
                    return nil
                }
                guard seenGroups.insert(groupId).inserted else {
                    unorderable = true
                    return nil
                }
                var seenOptions = Set<String>()
                let optionPayload = group["modifiers"]
                if let rawOptions = optionPayload as? [Any], rawOptions.count > 250 {
                    unorderable = true
                }
                let validOptions = PayloadRead.rows(optionPayload, limit: 250)
                    .filter {
                        guard let optionId = PayloadRead.id($0["id"]),
                              let numericId = FnbHandoff.actionInteger(optionId) else { return false }
                        return PayloadRead.bool($0["isActive"]) != false &&
                        PayloadRead.bool($0["isArchived"]) != true &&
                        !PayloadRead.text($0["title"] ?? $0["name"]).isEmpty &&
                        seenOptions.insert(String(numericId)).inserted
                    }
                if validOptions.count > 50 { unorderable = true }
                let options = validOptions.prefix(50)
                if options.isEmpty {
                    if minimum > 0 { unorderable = true }
                    return nil
                }
                let maxQuantity = PayloadRead.int(group["maxQuantity"], maximum: 50)
                let multi = PayloadRead.bool(group["isMultiSelect"]) ??
                    (PayloadRead.bool(group["maxOnePerSelection"]) == false ||
                     (maxQuantity.map { $0 > 1 } ?? false))
                // Only legacy maxQuantity uses zero as an unlimited sentinel.
                let explicitMaximum = PayloadRead.int(group["maximumSelections"], maximum: 50) ?? options.count
                let legacyMaximum = maxQuantity.flatMap { $0 > 0 ? $0 : nil } ?? options.count
                let maximum = min(multi ? options.count : 1, explicitMaximum, legacyMaximum)
                guard minimum <= maximum else {
                    unorderable = true
                    return nil
                }
                guard maximum > 0 else { return nil }
                let normalizedOptions = options.map { option -> [String: Any] in
                    ["id": PayloadRead.id(option["id"]) ?? "",
                     "name": PayloadRead.text(option["title"] ?? option["name"], fallback: "Option"),
                     "price": option["price"] ?? option["priceDiff"] ?? 0,
                     "isSelected": PayloadRead.bool(option["isSelected"]) == true,
                     "isDefault": PayloadRead.bool(option["isDefault"]) == true]
                }
                return ["id": groupId, "name": name.isEmpty ? "Options" : name,
                        "modifiers": normalizedOptions, "isMultiSelect": multi,
                        "maxOnePerSelection": PayloadRead.bool(group["maxOnePerSelection"]) != false,
                        "minimumSelections": minimum, "maximumSelections": maximum]
            }
            guard let cents = PayloadRead.cents(product["eventPrice"]) ?? PayloadRead.cents(product["price"]) else { return nil }
            seen.insert(id)
            let originalCents = PayloadRead.cents(product["originalPrice"]).flatMap { $0 > cents ? $0 : nil }
            return (position, FnbItem(id: id, categoryId: categoryId, category: categoryName,
                           name: PayloadRead.text(product["title"] ?? product["name"], fallback: "Item"),
                           detail: PayloadRead.text(product["description"]),
                           isAlcohol: PayloadRead.bool(product["isAlcohol"]) == true,
                           cents: cents,
                           originalCents: originalCents,
                           image: PayloadRead.artwork(product),
                           modifierGroups: groups,
                           isAvailable: !unorderable,
                           categoryOrder: PayloadRead.int(category?["orderId"], maximum: 100_000) ?? Int.max,
                           order: PayloadRead.int(entry["orderId"] ?? product["orderId"], maximum: 100_000) ?? Int.max))
        }
        return mapped.sorted { left, right in
            if left.1.categoryOrder != right.1.categoryOrder { return left.1.categoryOrder < right.1.categoryOrder }
            if left.1.order != right.1.order { return left.1.order < right.1.order }
            return left.0 < right.0
        }.prefix(500).map { $0.1 }
    }
}
