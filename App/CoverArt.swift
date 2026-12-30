import UIKit

enum CoverArt {
    static func make(for track: SpotifyTrack) async -> SongArt? {
        let image: UIImage?
        if DemoMode.isOn {
            image = await DemoMode.cover()
        } else {
            guard let url = track.coverURL,
                  let (data, response) = try? await URLSession.shared.data(from: url),
                  (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            image = UIImage(data: data)
        }
        guard let image, let cover = resize(image, 174).jpegData(compressionQuality: 0.8) else { return nil }
        CoverStore.save(cover, id: track.id)
        return SongArt(id: track.id, thumb: thumbnail(image), accent: accent(image))
    }

    // Must fit in the Live Activity state beside the text.
    private static func thumbnail(_ image: UIImage) -> Data? {
        for (side, quality) in [(48, 0.5), (40, 0.4), (32, 0.4), (24, 0.3)] {
            if let data = resize(image, CGFloat(side)).jpegData(compressionQuality: quality), data.count <= 1500 {
                return data
            }
        }
        return nil
    }

    private static func resize(_ image: UIImage, _ side: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let size = CGSize(width: side, height: side)
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    // The most colorful tone, averaged with weights so that one odd pixel can't win.
    private static func accent(_ image: UIImage) -> UInt32 {
        let side = 16
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        guard let source = resize(image, CGFloat(side)).cgImage,
              let context = CGContext(data: &pixels, width: side, height: side, bitsPerComponent: 8,
                                      bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 0x3A3A4A }
        context.draw(source, in: CGRect(x: 0, y: 0, width: side, height: side))
        var sums = (0.0, 0.0, 0.0), total = 0.0
        for index in stride(from: 0, to: pixels.count, by: 4) {
            let red = Double(pixels[index]), green = Double(pixels[index + 1]), blue = Double(pixels[index + 2])
            let high = max(red, green, blue), low = min(red, green, blue)
            let saturation = high > 0 ? (high - low) / high : 0
            let weight = 0.02 + saturation * saturation * (high / 255)
            sums = (sums.0 + red * weight, sums.1 + green * weight, sums.2 + blue * weight)
            total += weight
        }
        func channel(_ sum: Double) -> UInt32 { UInt32(min(255, max(0, sum / total))) }
        return channel(sums.0) << 16 | channel(sums.1) << 8 | channel(sums.2)
    }
}
