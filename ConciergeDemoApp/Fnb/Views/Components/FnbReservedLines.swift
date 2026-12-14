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

/// Reserves vertical space for a fixed set of text lines (one entry per line, in the given font)
/// so sibling cards in a carousel line up while content stays packed at the top.
struct FnbReservedLines<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let lineFonts: [Font]
    let spacing: CGFloat
    let content: Content

    init(lineFonts: [Font], spacing: CGFloat = 4, @ViewBuilder content: () -> Content) {
        self.lineFonts = lineFonts
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            content.fixedSize(horizontal: false, vertical: true)
        } else {
            ZStack(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: spacing) {
                    ForEach(lineFonts.indices, id: \.self) { index in Text(" ").font(lineFonts[index]) }
                }
                .hidden()
                .accessibilityHidden(true)
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
