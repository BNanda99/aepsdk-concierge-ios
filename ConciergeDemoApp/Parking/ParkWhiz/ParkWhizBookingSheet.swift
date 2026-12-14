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

import SwiftUI

struct ParkWhizCheckout: Identifiable {
    let id = UUID()
    let url: URL
    let identityRevision: Int
}

struct ParkWhizBookingSheet: View {
    let checkout: ParkWhizCheckout
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var bookings = ParkWhizBookingStore.shared

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                ParkWhizWebView(checkout: checkout)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                if let message = bookings.handoffStatus.message {
                    HStack(spacing: 12) {
                        Text(message)
                            .font(.footnote)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if bookings.handoffStatus == .rejected {
                            Button("Retry status") { bookings.retryStatus() }
                                .font(.footnote.weight(.semibold))
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle("Parking checkout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Close") { dismiss() } } }
        }
        .navigationViewStyle(.stack)
    }
}
