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

enum ParkingEventsMapper {
    static let searchParkingHint = "search-parking"
    static let maxEvents = 20

    /// Reads one event object, `[event]`, or `{ "events": [event] }`. Keeps vendor (date) order.
    static func map(_ payload: Any?) -> [ParkingEvent] {
        var seen = Set<String>()
        var events: [ParkingEvent] = []
        for row in rows(payload) {
            guard events.count < maxEvents else { break }
            guard let id = PayloadRead.id(row["event_id"]) else { continue }
            let title = PayloadRead.text(row["name"]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty, seen.insert(id).inserted else { continue }
            events.append(ParkingEvent(id: id, title: title,
                                       detail: ParkingEventTime.format(row["start_time"]) ?? ""))
        }
        return events
    }

    private static func rows(_ payload: Any?) -> [[String: Any]] {
        if let list = payload as? [Any] { return PayloadRead.rows(list, limit: 500) }
        guard let object = payload as? [String: Any] else { return [] }
        if let list = object["events"] as? [Any] { return PayloadRead.rows(list, limit: 500) }
        return object["event_id"] != nil ? [object] : []
    }

    /// `search-parking` lookup: the finalized action contract carries event IDs as strings.
    static func searchParking(eventId: String) -> [String: Any]? {
        guard let id = PayloadRead.id(eventId) else { return nil }
        return ["_sacramentokings": ["conciergeAction": ["searchParking": ["eventId": id]]]]
    }

    static func selectEventMessage(_ title: String) -> String {
        let safe = PayloadRead.text(title).replacingOccurrences(of: "[", with: "")
            .replacingOccurrences(of: "]", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        return safe.isEmpty ? "Finding parking for this game." : "Finding parking for \(String(safe.prefix(60)))."
    }
}
