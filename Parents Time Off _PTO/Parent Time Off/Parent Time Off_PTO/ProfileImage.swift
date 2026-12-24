//
//  ProfileImage.swift
//  MyApp
//
//  Created by Tracie Webster  on 12/23/26.
//

import SwiftUI
import ImageIO
import UniformTypeIdentifiers

/// Helpers for turning a picked photo into a small stored image and back.
/// Uses ImageIO so it works on both iOS and macOS.
enum ProfileImage {
    /// Shrinks a photo to at most `maxPixel` on its longest side and re-encodes
    /// it as JPEG, so profile photos stay small in the database.
    static func thumbnailData(from data: Data, maxPixel: Int = 512) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel
        ]
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }

        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            output, UTType.jpeg.identifier as CFString, 1, nil
        ) else { return nil }
        CGImageDestinationAddImage(
            destination,
            thumbnail,
            [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary
        )
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }

    static func image(from data: Data) -> Image? {
        guard
            let source = CGImageSourceCreateWithData(data as CFData, nil),
            let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { return nil }
        return Image(decorative: cgImage, scale: 1)
    }
}

/// A circular profile photo, or a placeholder person icon when there isn't one.
struct ProfileAvatar: View {
    let imageData: Data?
    var size: CGFloat = 96

    var body: some View {
        Group {
            if let imageData, let image = ProfileImage.image(from: imageData) {
                image
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "person.crop.circle.fill")
                    .resizable()
                    .scaledToFit()
                    // Visible on the white card the avatar sits on.
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(.circle)
        .accessibilityLabel("Profile photo")
    }
}

