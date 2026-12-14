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

/// Formats vendor timestamps such as `2026-12-13T18:00:00.000-08:00` as "Sat, Dec 13 · 6:00 PM".
/// The venue's offset is kept for display, so fans elsewhere still see the tip-off time on their
/// ticket; a timestamp without an offset is read in the device's zone.
enum ParkingEventTime {
    private static let regex = try? NSRegularExpression(
        pattern: #"^(\d{4})-(\d{2})-(\d{2})[Tt ](\d{2}):(\d{2})(?::(\d{2}))?(?:\.\d+)?\s*(Z|z|[+-]\d{2}:?\d{2})?$"#)

    static func format(_ raw: Any?, deviceZone: TimeZone = .current) -> String? {
        guard let text = (raw as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty,
              let regex,
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        func group(_ index: Int) -> String? {
            Range(match.range(at: index), in: text).map { String(text[$0]) }
        }
        guard let year = group(1).flatMap(Int.init), let month = group(2).flatMap(Int.init),
              let day = group(3).flatMap(Int.init), let hour = group(4).flatMap(Int.init),
              let minute = group(5).flatMap(Int.init),
              (1...12).contains(month), (1...31).contains(day), (0...23).contains(hour), (0...59).contains(minute),
              let zone = zone(group(7), deviceZone: deviceZone) else { return nil }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        guard let date = calendar.date(from: DateComponents(year: year, month: month, day: day,
                                                             hour: hour, minute: minute)),
              calendar.component(.day, from: date) == day,
              calendar.component(.month, from: date) == month else { return nil }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = zone
        formatter.dateFormat = "EEE, MMM d '\u{00B7}' h:mm a"
        return formatter.string(from: date)
    }

    private static func zone(_ offset: String?, deviceZone: TimeZone) -> TimeZone? {
        guard let offset, !offset.isEmpty else { return deviceZone }
        if offset.lowercased() == "z" { return TimeZone(secondsFromGMT: 0) }
        let digits = offset.dropFirst().replacingOccurrences(of: ":", with: "")
        guard digits.count == 4, let hours = Int(digits.prefix(2)), let minutes = Int(digits.suffix(2)),
              hours <= 18, minutes < 60 else { return nil }
        let seconds = (hours * 3600 + minutes * 60) * (offset.hasPrefix("-") ? -1 : 1)
        return TimeZone(secondsFromGMT: seconds)
    }
}
