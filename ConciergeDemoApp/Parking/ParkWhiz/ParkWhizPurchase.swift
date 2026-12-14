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

enum ParkWhizPurchase {
    static func isAllowedURL(_ url: URL) -> Bool {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.scheme?.lowercased() == "https", parts.user == nil, parts.password == nil,
              parts.port == nil || parts.port == 443,
              let host = parts.host?.lowercased() else { return false }
        return host == "parkwhiz.com" || host.hasSuffix(".parkwhiz.com")
    }

    static func bookingId(_ body: Any) -> String? {
        let object: [String: Any]?
        if let source = body as? String {
            guard source.utf8.count <= 16_384, let data = source.data(using: .utf8) else { return nil }
            object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        } else {
            object = PayloadRead.object(body)
        }
        guard let object, object["source"] as? String == "ParkWhiz",
              object["action"] as? String == "purchase",
              let value = PayloadRead.object(object["value"]), value["status"] as? String == "success" else { return nil }
        return PayloadRead.string(value["bookingId"])
    }
}

enum ParkWhizHandoffStatus: Equatable {
    case idle
    case sending
    case succeeded
    case rejected
    case uncertain
    case recordingFailed

    var message: String? {
        switch self {
        case .idle: return nil
        case .sending: return "Sending booking status…"
        case .succeeded: return "Booking status sent."
        case .rejected: return "Booking status was rejected."
        case .uncertain: return "Status delivery couldn't be confirmed. No retry is available."
        case .recordingFailed: return "Booking details couldn't be saved."
        }
    }
}
