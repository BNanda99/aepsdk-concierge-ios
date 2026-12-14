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
import AEPBrandConcierge

enum FnbHandoff {
    static let viewMenuHint = "view-menu"

    private static func action(_ name: String, fields: [String: Any]) -> [String: Any] {
        ["_sacramentokings": ["conciergeAction": [name: fields]]]
    }

    /// `view-menu` uses a string location ID and no local action metadata.
    static func viewMenu(locationId: String) -> [String: Any] {
        guard let id = PayloadRead.id(locationId) else { return [:] }
        return action("viewMenu", fields: ["locationId": id])
    }

    static func viewMenuCopy(_ title: String) -> String {
        let name = PayloadRead.text(title).replacingOccurrences(of: "[", with: "")
            .replacingOccurrences(of: "]", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "Opening the menu." : "Opening the menu at \(String(name.prefix(60)))."
    }

    static let addToCartHint = "add-to-cart"

    static func actionInteger(_ value: String) -> Int64? {
        guard value.range(of: #"^[0-9]{1,19}$"#, options: .regularExpression) != nil else { return nil }
        return Int64(value)
    }

    /// Only selected modifiers are sent. Held order/event state stays separate from this action.
    /// Item and order notes are sanitized and sent as `note` only when non-blank.
    static func addToCart(lines: [FnbLine], menuItems: [String: FnbItem] = [:],
                          orderNote: String? = nil) -> [String: Any]? {
        guard !lines.isEmpty, lines.count <= 20 else { return nil }
        var products: [[String: Any]] = []
        for line in lines {
            guard let productId = actionInteger(line.id), let location = actionInteger(line.locationId),
                  productId >= 0, location >= 0, (1...99).contains(line.quantity) else { return nil }
            if let item = menuItems[line.id] {
                guard item.isAvailable, modifierSelections(line.selectedModifiers, match: item) else { return nil }
            }
            var groups: [[String: Any]] = []
            var seenGroups = Set<String>()
            for selection in line.selectedModifiers {
                guard !selection.modifiers.isEmpty else { continue }
                let menuGroup = menuItems[line.id]?.modifierGroups.first {
                    PayloadRead.id($0["id"]) == selection.groupId
                }
                let isMultiSelect = PayloadRead.bool(menuGroup?["isMultiSelect"]) ?? selection.isMultiSelect
                guard seenGroups.insert(selection.groupId).inserted, groups.count < 20,
                      Set(selection.modifiers).count == selection.modifiers.count,
                      isMultiSelect || selection.modifiers.count == 1 else { return nil }
                guard selection.options == nil ||
                        Set(selection.modifiers).isSubset(of: Set(selection.options ?? [])) else { return nil }
                var modifiers: [[String: Any]] = []
                for modifier in selection.modifiers {
                    guard let id = actionInteger(modifier) else { return nil }
                    modifiers.append(["id": id, "isSelected": true])
                }
                groups.append(["isMultiSelect": isMultiSelect, "modifiers": modifiers])
            }
            var product: [String: Any] = [
                "locationId": location, "productId": productId, "quantity": line.quantity
            ]
            if !groups.isEmpty { product["modifierGroups"] = groups }
            if let note = FnbNote.sanitize(line.note) { product["note"] = note }
            products.append(product)
        }
        var addToCart: [String: Any] = ["products": products]
        if let note = FnbNote.sanitize(orderNote) { addToCart["note"] = note }
        let fields = action("addToCart", fields: addToCart)
        return JSONSerialization.isValidJSONObject(fields) ? fields : nil
    }

    private static func modifierSelections(_ selections: [FnbModifierSelection], match item: FnbItem) -> Bool {
        let groups = Dictionary(grouping: selections.filter { !$0.modifiers.isEmpty }, by: \.groupId)
        let knownIds = Set(item.modifierGroups.compactMap { PayloadRead.id($0["id"]) })
        guard Set(groups.keys).isSubset(of: knownIds) else { return false }
        return item.modifierGroups.allSatisfy { group in
            guard let groupId = PayloadRead.id(group["id"]),
                  let minimum = PayloadRead.int(group["minimumSelections"], maximum: 50),
                  let maximum = PayloadRead.int(group["maximumSelections"], maximum: 50) else { return false }
            let selected = groups[groupId] ?? []
            guard selected.count <= 1 else { return false }
            let options = Set(PayloadRead.rows(group["modifiers"], limit: 50).compactMap { PayloadRead.id($0["id"]) })
            let ids = selected.first?.modifiers ?? []
            return ids.count >= minimum && ids.count <= maximum && Set(ids).isSubset(of: options)
        }
    }

    static func removeFromCart(locationId: String?, productId: String?, modifiers: String?) -> [String: Any]? {
        guard let location = locationId.flatMap(actionInteger),
              let product = productId.flatMap(actionInteger) else { return nil }
        var fields: [String: Any] = ["locationId": location, "productId": product]
        let selectedModifiers = PayloadRead.text(modifiers).trimmingCharacters(in: .whitespacesAndNewlines)
        if !selectedModifiers.isEmpty && selectedModifiers != "No modifiers" {
            fields["modifier"] = selectedModifiers
        }
        return action("removeFromCart", fields: ["products": [fields]])
    }

    static func checkoutURL(base: String, venueId: String, eventId: String, guid: String,
                            allowedHosts: Set<String> = ["tapin2.co"]) -> URL? {
        guard let venue = PayloadRead.urlId(venueId), let event = PayloadRead.urlId(eventId), let order = PayloadRead.urlId(guid),
              let components = URLComponents(string: base.trimmingCharacters(in: .whitespacesAndNewlines)),
              components.scheme?.lowercased() == "https",
              let host = components.host?.lowercased(),
              allowedHosts.contains(where: { approved in
                  let approved = approved.lowercased()
                  return !approved.isEmpty && (host == approved || host.hasSuffix("." + approved))
              }),
              components.user == nil, components.password == nil,
              (components.path.isEmpty || components.path == "/"),
              components.query == nil, components.fragment == nil else { return nil }
        var destination = components
        destination.path = "/Review/Index/\(venue)"
        destination.queryItems = [URLQueryItem(name: "eventId", value: event),
                                  URLQueryItem(name: "orderId", value: order)]
        return destination.url
    }

    static func cartAddMessage(lines: [FnbLine], locationName: String?) -> String {
        let safeLocation = PayloadRead.text(locationName)
        let heading = safeLocation.isEmpty ? "Adding to your cart:" : "Adding to your cart from \(safeLocation):"
        let rows = lines.prefix(5).map { line in
            let name = PayloadRead.text(line.name, fallback: "Item")
            let note = PayloadRead.text(FnbNote.sanitize(line.note))
            return "• \(line.quantity) × \(name)\(note.isEmpty ? "" : " (\(note))")"
        }
        let remaining = lines.count - rows.count
        let tail = remaining > 0 ? ["• and \(remaining) more item\(remaining == 1 ? "" : "s")"] : []
        return ([heading] + rows + tail).joined(separator: "\n")
    }

    static func neverStarted(_ error: ConciergeDataHandoffError) -> Bool {
        switch error {
        case .chatInProgress, .noActiveSession, .missingEventData, .emptyXdmFields,
             .invalidXdmFieldValue, .reservedKeyCollision: return true
        default: return false
        }
    }

    static func retryMessage(_ error: ConciergeDataHandoffError) -> String {
        switch error {
        case .chatInProgress:
            return "Wait for the current response before trying again."
        case .noActiveSession:
            return "Open Concierge before trying this action again."
        default:
            return "This action couldn't be sent. Please try again."
        }
    }
}

typealias FnbSend = (_ hint: String, _ fields: [String: Any], _ copy: String,
                     _ completion: @escaping @MainActor (Result<Void, ConciergeDataHandoffError>) -> Void) throws -> Void
