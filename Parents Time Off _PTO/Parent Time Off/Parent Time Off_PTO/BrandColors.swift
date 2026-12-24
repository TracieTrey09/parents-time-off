//
//  BrandColors.swift
//  MyApp
//
//  Created by Tracie Webster  on 12/23/26.
//

import SwiftUI

/// Colors taken from the app logo (orange, teal and plum on cream), so the app
/// feels like one product. The accent color itself (buttons, links, the selected
/// tab) is the logo's plum and lives in the asset catalog.
extension Color {
    /// The deep background used on the splash and onboarding screens, from a glow
    /// of plum at the top left, through near-black, to a warm brown at the bottom
    /// right. White text reads well on all of it.
    static let emberStart = Color(red: 0.33, green: 0.13, blue: 0.27)
    static let emberMiddle = Color(red: 0.14, green: 0.08, blue: 0.10)
    static let emberEnd = Color(red: 0.29, green: 0.17, blue: 0.08)

    // The four logo colors live in the asset catalog, and Xcode generates
    // Color.brandCream, .brandOrange, .brandTeal and .brandPlum from them:
    // cream #FFF4E6, orange #E8590C, teal #0F8B8D, plum #8E1C6B.

    /// Text on the white onboarding buttons.
    static let brandOnWhite = Color.brandPlum

    /// The accent for buttons and links: the logo's plum, lightened in dark mode so
    /// it stays readable. It comes from the AccentColor asset.
    static let brandAccent = Color("AccentColor")

    // Color.brandTealText and .brandOrangeText are also generated from the asset
    // catalog. They're a deeper teal and orange for small text, so it stays
    // readable on white and cream, and lighter in dark mode. The exact logo colors
    // are used for shapes and icons.
}

extension ShapeStyle where Self == LinearGradient {
    /// The dark ember gradient behind the splash and onboarding screens.
    static var ember: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: .emberStart, location: 0),
                .init(color: .emberMiddle, location: 0.55),
                .init(color: .emberEnd, location: 1)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

extension View {
    /// Plum as the accent for buttons and links inside a screen. (The tab bar
    /// itself is tinted orange.)
    func brandScreen() -> some View {
        tint(Color.brandAccent)
    }

    /// Puts a list or form on the logo's cream (a deep neutral in dark mode)
    /// instead of the default grey. Apply it to the list or form itself.
    func brandListBackground() -> some View {
        scrollContentBackground(.hidden)
            .background(Color("ScreenBackground").ignoresSafeArea())
    }

    /// Like `brandListBackground`, but white (a deep neutral in dark mode). For the
    /// five tab screens; sheets keep the cream.
    func brandTabBackground() -> some View {
        scrollContentBackground(.hidden)
            .background(Color("TabBackground").ignoresSafeArea())
    }
}
