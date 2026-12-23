import SwiftUI
import ImageIO
import UIKit

/// Image loading tuned for long scrolling lists of crests and portraits:
/// memory cache → disk cache → network, with in-flight de-duplication and ImageIO
/// downsampling off the main thread (decoding a 300px PNG into a 40pt circle wastes memory).
actor ImagePipeline {
    static let shared = ImagePipeline()

    private let memory = NSCache<NSString, UIImage>()
    private var inflight: [String: Task<UIImage?, Never>] = [:]
    private let session: URLSession
    private let diskDir: URL

    init() {
        memory.countLimit = 600
        memory.totalCostLimit = 80 * 1024 * 1024
        let cfg = URLSessionConfiguration.default
        cfg.httpMaximumConnectionsPerHost = 6
        cfg.timeoutIntervalForRequest = 15
        session = URLSession(configuration: cfg)
        let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.id)
            ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        diskDir = base.appending(path: "Library/Caches/images", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: diskDir, withIntermediateDirectories: true)
    }

    nonisolated func cached(_ url: URL, pixelSize: CGFloat) -> UIImage? {
        memory.object(forKey: Self.key(url, pixelSize) as NSString)
    }

    func image(for url: URL, pixelSize: CGFloat) async -> UIImage? {
        let key = Self.key(url, pixelSize)
        if let hit = memory.object(forKey: key as NSString) { return hit }
        if let task = inflight[key] { return await task.value }
        let file = diskDir.appending(path: Self.fileName(url))
        let session = self.session
        let task = Task<UIImage?, Never>.detached(priority: .userInitiated) {
            var data = try? Data(contentsOf: file)
            if data == nil {
                guard let result = try? await session.data(from: url) else { return nil }
                let (d, resp) = result
                guard (resp as? HTTPURLResponse)?.statusCode == 200, !d.isEmpty else { return nil }
                try? d.write(to: file, options: .atomic)
                data = d
            }
            return data.flatMap { Self.downsample($0, maxPixel: pixelSize) }
        }
        inflight[key] = task
        let img = await task.value
        inflight[key] = nil
        if let img { memory.setObject(img, forKey: key as NSString, cost: Int(img.size.width * img.size.height * img.scale * img.scale * 4)) }
        return img
    }

    func clearDisk() {
        memory.removeAllObjects()
        try? FileManager.default.removeItem(at: diskDir)
        try? FileManager.default.createDirectory(at: diskDir, withIntermediateDirectories: true)
    }

    nonisolated func diskSize() -> Int64 {
        let files = (try? FileManager.default.contentsOfDirectory(at: diskDir, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return files.reduce(0) { $0 + Int64((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
    }

    private static func key(_ url: URL, _ px: CGFloat) -> String { "\(url.absoluteString)@\(Int(px))" }
    private static func fileName(_ url: URL) -> String {
        var h: UInt64 = 0xcbf29ce484222325
        for b in url.absoluteString.utf8 { h = (h ^ UInt64(b)) &* 0x100000001b3 }
        return String(h, radix: 16)
    }

    static func downsample(_ data: Data, maxPixel: CGFloat) -> UIImage? {
        let opts = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let src = CGImageSourceCreateWithData(data as CFData, opts) else { return nil }
        let thumbOpts = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(maxPixel, 16),
        ] as CFDictionary
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, thumbOpts) else { return nil }
        return UIImage(cgImage: cg)
    }
}

/// Async image with crossfade and a designed fallback. Never shows a random/borrowed image:
/// if the URL is missing or fails, the fallback (initials or crest glyph) is drawn instead.
struct RemoteImage<Fallback: View>: View {
    let url: URL?
    var size: CGFloat
    var contentMode: ContentMode = .fit
    @ViewBuilder var fallback: () -> Fallback

    @Environment(\.displayScale) private var scale
    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: contentMode)
                    .transition(.opacity)
            } else if failed || url == nil {
                fallback()
            } else {
                Color.clear
            }
        }
        .frame(width: size, height: size)
        .task(id: url) {
            guard let url else { return }
            let px = size * scale
            if let hit = ImagePipeline.shared.cached(url, pixelSize: px) { image = hit; return }
            let img = await ImagePipeline.shared.image(for: url, pixelSize: px)
            withAnimation(.easeOut(duration: 0.18)) {
                if let img { image = img } else { failed = true }
            }
        }
    }
}
