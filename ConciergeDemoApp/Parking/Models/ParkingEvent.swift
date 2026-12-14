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

enum ParkingCardTypes {
    /// `entity_info`: an event the fan can park for - `{ event_id, name, start_time, end_time }`.
    static let events = "kings.parkingevents"
}

struct ParkingEventOptions {
    var ctaLabel = "See parking"
    var pendingCtaLabel = "Finding lots\u{2026}"
}

struct ParkingEvent: Identifiable, Equatable {
    let id: String
    let title: String
    let detail: String

    var tile: FnbStand {
        FnbStand(id: id, title: title, description: "", section: nil, detail: detail,
                 isOpen: true, image: nil, order: 0)
    }
}
