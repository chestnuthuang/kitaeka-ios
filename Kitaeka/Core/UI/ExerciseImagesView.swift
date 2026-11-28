import ImageIO
import SwiftUI
import UIKit

/// An exercise's bundled pictures with their credit (SPEC §7 動作圖片), or the neutral placeholder when there are
/// none. Several pictures page left and right, e.g. start and end position; GIFs play.
struct ExerciseImagesView: View {
    let images: [ExerciseImage]
    var height: CGFloat = 220

    @State private var page = 0

    var body: some View {
        if images.isEmpty {
            Text("示範圖（尚無授權圖片）")
                .textRole(.secondary)
                .foregroundStyle(Palette.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 120)
                .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cornerRadius))
                .accessibilityLabel("沒有示範圖")
        } else {
            VStack(alignment: .leading, spacing: 6) {
                TabView(selection: $page) {
                    ForEach(Array(images.enumerated()), id: \.offset) { index, image in
                        BundledImage(file: image.file)
                            .padding(8)
                            .tag(index)
                            .accessibilityLabel(images.count > 1 ? "示範圖 \(index + 1)／\(images.count)" : "示範圖")
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: images.count > 1 ? .always : .never))
                .indexViewStyle(.page(backgroundDisplayMode: .always))
                .frame(height: height)
                // Line drawings have no background of their own, so they stay on white in dark mode too.
                .background(Color.white, in: RoundedRectangle(cornerRadius: Metrics.cornerRadius))
                .clipShape(RoundedRectangle(cornerRadius: Metrics.cornerRadius))
                if images.count == 2 {
                    Text(page == 0 ? "起始姿勢・左右滑動看結束姿勢" : "結束姿勢")
                        .textRole(.caption)
                        .foregroundStyle(Palette.textSecondary)
                }
                credits
            }
        }
    }

    /// One line per distinct author and licence, linking to the file page.
    private var credits: some View {
        let unique = images.reduce(into: [ExerciseImage]()) { result, image in
            if !result.contains(where: { $0.author == image.author && $0.license == image.license }) { result.append(image) }
        }
        return ForEach(unique, id: \.file) { image in
            HStack(spacing: 4) {
                Text("圖：\(image.author)・\(image.license)\(image.modified ? "・已修改" : "")")
                if let url = URL(string: image.sourceURL) {
                    Link("來源", destination: url)
                }
            }
            .textRole(.caption)
            .foregroundStyle(Palette.textSecondary)
        }
    }
}

/// A picture from `Resources/ExerciseImages`; GIFs animate.
private struct BundledImage: View {
    let file: String

    var body: some View {
        if let image = Self.load(file) {
            AnimatedImageView(image: image)
        } else {
            Image(systemName: "photo")
                .foregroundStyle(Palette.textSecondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    static func load(_ file: String) -> UIImage? {
        let name = (file as NSString).deletingPathExtension
        let ext = (file as NSString).pathExtension
        guard let url = Bundle.main.url(forResource: name, withExtension: ext) else { return nil }
        guard ext.lowercased() == "gif" else { return UIImage(contentsOfFile: url.path) }
        return animatedGIF(url)
    }

    /// Frames scaled down to keep memory small, with their own delays.
    private static func animatedGIF(_ url: URL) -> UIImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 480]
        var frames: [UIImage] = []
        var duration = 0.0
        for index in 0..<CGImageSourceGetCount(source) {
            guard let frame = CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary) else { continue }
            frames.append(UIImage(cgImage: frame))
            let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            let delay = (gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double) ?? (gif?[kCGImagePropertyGIFDelayTime] as? Double) ?? 0.1
            duration += delay > 0.01 ? delay : 0.1
        }
        return frames.isEmpty ? nil : UIImage.animatedImage(with: frames, duration: duration)
    }
}

/// UIImageView plays animated images, which SwiftUI's Image does not.
private struct AnimatedImageView: UIViewRepresentable {
    let image: UIImage

    func makeUIView(context: Context) -> UIImageView {
        let view = UIImageView(image: image)
        view.contentMode = .scaleAspectFit
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        return view
    }

    func updateUIView(_ view: UIImageView, context: Context) {
        view.image = image
    }
}
