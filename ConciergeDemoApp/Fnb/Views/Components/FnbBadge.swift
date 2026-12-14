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
import AEPBrandConcierge

/// Section badge on a location card, styled with the product-card badge tokens.
struct FnbBadge: View {
    @Environment(\.conciergeTheme) private var theme
    let text: String

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .foregroundColor(theme.colors.productCard.badgeTextColor.color)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(theme.colors.productCard.badgeBackgroundColor.color,
                        in: RoundedRectangle(cornerRadius: FnbStyle.dimension("--simple-card-badge-border-radius",
                                                                              theme: theme, fallback: 0),
                                             style: .continuous))
    }
}
