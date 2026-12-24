//
//  SplashView.swift
//  MyApp
//
//  Created by Tracie Webster  on 12/23/26.
//

import SwiftUI

/// The first thing people see: the logo on the dark ember background. It matches
/// the launch screen color, so opening the app feels like one smooth moment.
struct SplashView: View {
    var body: some View {
        ZStack {
            Rectangle()
                .fill(.ember)
                .ignoresSafeArea()

            Image("AppLogo")
                .resizable()
                .scaledToFit()
                .containerRelativeFrame(.horizontal) { width, _ in width * 0.55 }
                .clipShape(.rect(cornerRadius: 56, style: .continuous))
                .shadow(color: .black.opacity(0.35), radius: 24, y: 12)
                .accessibilityLabel("Parents Time Off")
        }
    }
}

#Preview {
    SplashView()
}
