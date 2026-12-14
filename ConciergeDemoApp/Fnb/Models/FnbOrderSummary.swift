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

struct FnbOrderSummary {
    let id: String
    let guid: String?
    let venueName: String?
    let lines: [FnbOrderLine]
    let linesComplete: Bool
    let paid: Bool
    let subtotal: Int?
    let tax: Int?
    let fees: Int?
    let discount: Int?
    let tip: Int?
    let total: Int?
    /// Order-level `note`, parsed for the model only; not displayed.
    let note: String?

    static func map(_ payload: Any?, fallbackId: Any?) -> FnbOrderSummary? {
        guard let order = PayloadRead.object(payload),
              let numericId = PayloadRead.integerId(order["id"]) ?? PayloadRead.integerId(fallbackId),
              numericId >= 0 else { return nil }
        let id = String(numericId)
        let locationRows = PayloadRead.rows(order["distinctLocations"], limit: 100)
        var locationNames: [String: String] = [:]
        for location in locationRows {
            guard let locationId = PayloadRead.id(location["id"]) else { continue }
            let name = PayloadRead.text(location["title"] ?? location["name"])
            if !name.isEmpty { locationNames[locationId] = name }
        }
        if let location = PayloadRead.object(order["location"]),
           let locationId = PayloadRead.id(location["id"]) {
            let name = PayloadRead.text(location["title"] ?? location["name"])
            if !name.isEmpty { locationNames[locationId] = name }
        }
        var seenLines = Set<String>()
        let rawItems = order["items"] as? [Any]
        let mappedLines = PayloadRead.rows(order["items"], limit: 500).compactMap { row -> FnbOrderLine? in
            guard let line = FnbOrderLine.map(row, locationNames: locationNames),
                  seenLines.insert(line.id).inserted else { return nil }
            return line
        }
        let lines = Array(mappedLines.prefix(50))
        let linesComplete = rawItems?.count == lines.count
        let lineSum = linesComplete ? FnbOrderLine.checkedSubtotal(lines) : nil
        let subtotal = PayloadRead.cents(order["subtotalNet"]) ?? lineSum
        let tax = PayloadRead.cents(order["taxAddedNet"]) ?? 0
        let fees = PayloadRead.cents(order["feeAddedNet"]) ?? 0
        let discount = PayloadRead.cents(order["discountNet"], allowNegative: true) ?? 0
        let tip = PayloadRead.cents(order["tipNet"]) ?? 0
        return FnbOrderSummary(id: id, guid: PayloadRead.id(order["guid"]),
                               venueName: PayloadRead.text(PayloadRead.object(order["venue"])?["title"]).nilIfEmpty,
                               lines: lines, linesComplete: linesComplete,
                               paid: PayloadRead.bool(order["isPaidInFull"] ?? order["isPaid"]) == true ||
                               (order["status"] as? String)?.lowercased() == "paid",
                               subtotal: subtotal, tax: tax, fees: fees, discount: abs(discount),
                               tip: tip, total: PayloadRead.cents(order["totalNet"]),
                               note: FnbNote.sanitize(PayloadRead.text(order["note"])))
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

struct FnbOrderLine {
    let id: String
    let productId: String?
    let locationId: String?
    let title: String
    let quantity: Int
    let pricePer: Int
    let subtotal: Int?
    let modifiers: String
    let standName: String?
    let note: String?

    static func map(_ row: [String: Any], locationNames: [String: String]) -> FnbOrderLine? {
        guard let id = PayloadRead.id(row["id"]),
              let quantity = PayloadRead.int(row["quantity"], minimum: 1),
              quantity <= 99 else { return nil }
        let product = PayloadRead.object(row["product"]) ?? [:]
        let title = PayloadRead.text(product["title"] ?? product["name"])
        guard !title.isEmpty else { return nil }
        let price = PayloadRead.cents(row["pricePer"] ?? row["unitPrice"]) ?? 0
        let subtotal: Int?
        if let amount = PayloadRead.cents(row["subtotal"]) {
            subtotal = amount
        } else {
            let (amount, overflow) = price.multipliedReportingOverflow(by: quantity)
            subtotal = !overflow && amount <= 1_000_000_000 ? amount : nil
        }
        return FnbOrderLine(
            id: id,
            productId: PayloadRead.id(product["id"]),
            locationId: PayloadRead.id(row["locationId"]),
            title: title,
            quantity: quantity,
            pricePer: price,
            subtotal: subtotal,
            modifiers: modifierSummary(row),
            standName: PayloadRead.id(row["locationId"]).flatMap { locationNames[$0] },
            note: FnbNote.sanitize(PayloadRead.text(row["note"]))
        )
    }

    static func checkedSubtotal(_ lines: [FnbOrderLine]) -> Int? {
        var total = 0
        for line in lines {
            guard let subtotal = line.subtotal else { return nil }
            let (sum, overflow) = total.addingReportingOverflow(subtotal)
            guard !overflow, sum <= 1_000_000_000 else { return nil }
            total = sum
        }
        return total
    }

    private static func modifierSummary(_ row: [String: Any]) -> String {
        let rawModifiers = row["modifiers"] as? [Any] ?? []
        let list = rawModifiers.prefix(100).compactMap { modifier -> String? in
            if let modifier = modifier as? String { return PayloadRead.text(modifier).nilIfEmpty }
            guard let modifier = PayloadRead.object(modifier) else { return nil }
            return PayloadRead.text(modifier["title"] ?? modifier["name"]).nilIfEmpty
        }
        let source = list.isEmpty
            ? (PayloadRead.string(row["modifier"]) ?? "").split(separator: ",").map(String.init)
            : list
        let labels = source.map { PayloadRead.text($0) }.filter { !$0.isEmpty }.prefix(10)
        return labels.isEmpty ? "No modifiers" : labels.joined(separator: ", ")
    }
}
