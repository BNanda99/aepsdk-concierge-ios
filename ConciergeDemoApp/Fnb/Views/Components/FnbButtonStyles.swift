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

struct FnbPrimaryButtonStyle: ButtonStyle {
    @Environment(\.conciergeTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var minimumHeight: CGFloat?
    /// Looks disabled but stays tappable, so a tap can explain what is missing.
    var isMuted = false

    func makeBody(configuration: Configuration) -> some View {
        let height = max(44, minimumHeight ?? FnbStyle.buttonHeight(theme))
        let shape = RoundedRectangle(cornerRadius: min(FnbStyle.buttonRadius(theme), height / 2),
                                     style: .continuous)
        return configuration.label
            .font(.subheadline.weight(.bold))
            .lineLimit(nil)
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(.center)
            .foregroundColor(isEnabled ? FnbStyle.onAccent(theme) : FnbStyle.secondaryText(theme))
            .padding(.horizontal, dynamicTypeSize.isAccessibilitySize ? 8 : 16)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: height)
            .background((isEnabled && !isMuted ? FnbStyle.accent(theme) : FnbStyle.disabled(theme))
                .opacity(configuration.isPressed ? 0.8 : 1), in: shape)
            .contentShape(shape)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Accent capsule that hugs its label, used for card actions such as "View menu".
struct FnbCapsuleButtonStyle: ButtonStyle {
    @Environment(\.conciergeTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: theme.layout.productCardCtaButtonBorderRadius, style: .continuous)
        return configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundColor(isEnabled ? theme.colors.productCardCtaButton.text.color : FnbStyle.secondaryText(theme))
            .padding(.horizontal, theme.layout.productCardCtaButtonHorizontalPadding)
            .padding(.vertical, theme.layout.productCardCtaButtonVerticalPadding)
            .frame(minHeight: 44)
            .background((isEnabled ? theme.colors.productCardCtaButton.background.color : FnbStyle.disabled(theme))
                .opacity(configuration.isPressed ? 0.8 : 1), in: shape)
            .contentShape(shape)
    }
}
