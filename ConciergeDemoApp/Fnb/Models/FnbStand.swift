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

struct FnbStand: Identifiable {
    let id: String
    let title: String
    let description: String
    let section: String?
    let detail: String
    let isOpen: Bool
    let image: URL?
    let order: Int

    static func map(_ payload: Any?, options: FnbLocationOptions = FnbLocationOptions()) -> [FnbStand] {
        let root = PayloadRead.object(payload)
        let values = PayloadRead.rows(root?["locations"] ?? root?["results"] ?? root?["data"] ?? payload, limit: 500)
        var seen = Set<String>()
        let mapped = values.enumerated().compactMap { position, row -> (Int, FnbStand)? in
            guard let id = PayloadRead.id(row["id"] ?? row["locationId"]),
                  PayloadRead.bool(row["isActive"]) != false, seen.insert(id).inserted else { return nil }
            let open = PayloadRead.bool(row["isPaused"]) != true &&
                PayloadRead.bool(row["orderingEnabled"] ?? row["isOrderingEnabled"]) != false
            let section = PayloadRead.string(row["section"]).map {
                options.sectionLabelPrefix + String(PayloadRead.text($0).prefix(16))
            }.flatMap { $0 == options.sectionLabelPrefix ? nil : $0 }
            let wait = PayloadRead.string(row["waitTime"]).map { String(PayloadRead.text($0).prefix(40)) }
                .flatMap { $0.isEmpty ? nil : $0 }
            let isPickup = PayloadRead.bool(row["isPickup"]) != false
            let isDelivery = PayloadRead.bool(row["isDelivery"]) == true
            let detail = !open ? "\(options.closedLabel) right now" :
                [wait, isDelivery ? (wait == nil ? "Delivery to your seat" : "Delivery") : nil,
                 wait == nil && !isDelivery && isPickup ? "Pickup" : nil]
                .compactMap { $0 }.joined(separator: " · ")
            let image = PayloadRead.httpsImage(row["imageUrlMobile"]) ?? PayloadRead.artwork(row)
            return (position, FnbStand(id: id,
                            title: PayloadRead.text(row["title"] ?? row["name"] ?? row["label"], fallback: "Location"),
                            description: PayloadRead.text(row["description"]),
                            section: open ? section : nil,
                            detail: detail,
                            isOpen: open,
                            image: image,
                            order: PayloadRead.int(row["orderId"], maximum: 100_000) ?? Int.max))
        }
        return mapped.sorted { left, right in
            left.1.order == right.1.order ? left.0 < right.0 : left.1.order < right.1.order
        }.prefix(50).map { $0.1 }
    }
}
