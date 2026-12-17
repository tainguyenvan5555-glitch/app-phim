import UIKit

import ImageIO

#if canImport(libwebp)

import libwebp

#endif


final class ImageLoader {

    static let shared = ImageLoader()


    private let cache = NSCache<NSURL, UIImage>()

    private let session: URLSession


    private init() {

        let c = URLSessionConfiguration.default

        c.timeoutIntervalForRequest = 15

        c.httpMaximumConnectionsPerHost = 4

        c.requestCachePolicy = .returnCacheDataElseLoad

        c.urlCache = URLCache(memoryCapacity: 4 << 20, diskCapacity: 80 << 20, diskPath: "img")

        session = URLSession(configuration: c)

        cache.totalCostLimit = 24 << 20

    }


    @discardableResult

    func load(_ url: URL, maxPixel: CGFloat, completion: @escaping (UIImage?) -> Void) -> URLSessionDataTask? {

        if let img = cache.object(forKey: url as NSURL) { completion(img); return nil }

        return attempt(ImageLoader.candidates(for: url), index: 0, key: url, maxPixel: maxPixel, completion: completion)

    }


    private func attempt(_ list: [URL], index: Int, key: URL, maxPixel: CGFloat,

                         completion: @escaping (UIImage?) -> Void) -> URLSessionDataTask? {

        guard index < list.count else {

            DispatchQueue.main.async { completion(nil) }

            return nil

        }

        let task = session.dataTask(with: list[index]) { [weak self] data, response, error in

            guard let self = self else { return }

            if (error as NSError?)?.code == NSURLErrorCancelled {

                DispatchQueue.main.async { completion(nil) }

                return

            }

            var image: UIImage?

            if let http = response as? HTTPURLResponse, http.statusCode == 200, let data = data {

                image = ImageLoader.decode(data, maxPixel: maxPixel)

            }

            if let image = image {

                let cost = Int(image.size.width * image.size.height * image.scale * image.scale * 4)

                self.cache.setObject(image, forKey: key as NSURL, cost: cost)

                DispatchQueue.main.async { completion(image) }

            } else {

                _ = self.attempt(list, index: index + 1, key: key, maxPixel: maxPixel, completion: completion)

            }

        }

        task.resume()

        return task

    }


    /// Thứ tự thử: ảnh gốc (giải mã WebP tại máy) -> các dịch vụ đổi sang JPEG.

    private static func candidates(for url: URL) -> [URL] {

        guard let host = url.host, host.hasSuffix("wsrv.nl"),

              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,

              let original = items.first(where: { $0.name == "url" })?.value,

              let originalURL = URL(string: original) else { return [url] }


        func build(_ base: String, _ q: [URLQueryItem]) -> URL? {

            guard var c = URLComponents(string: base) else { return nil }

            c.queryItems = q

            return c.url

        }

        let src = URLQueryItem(name: "url", value: original)

        let resize = [("w", "240"), ("h", "360"), ("fit", "cover"), ("output", "jpg"), ("q", "70")]

            .map { URLQueryItem(name: $0.0, value: $0.1) }


        var list = [originalURL]

        if let u = build("https://phimapi.com/image.php", [src]) { list.append(u) }

        list.append(url)

        if let u = build("https://images.weserv.nl/", [src] + resize) { list.append(u) }

        return list

    }


    private static func decode(_ data: Data, maxPixel: CGFloat) -> UIImage? {

        if let img = downsample(data, maxPixel: maxPixel) { return img }

        if isWebP(data) { return decodeWebP(data) }

        return nil

    }


    private static func isWebP(_ d: Data) -> Bool {

        guard d.count > 12 else { return false }

        return d.prefix(4) == Data("RIFF".utf8) && d.subdata(in: 8..<12) == Data("WEBP".utf8)

    }


    private static func decodeWebP(_ data: Data) -> UIImage? {

        #if canImport(libwebp)

        var w: Int32 = 0

        var h: Int32 = 0

        let rgba: UnsafeMutablePointer<UInt8>? = data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) -> UnsafeMutablePointer<UInt8>? in

            guard let base = raw.bindMemory(to: UInt8.self).baseAddress else { return nil }

            return WebPDecodeRGBA(base, raw.count, &w, &h)

        }

        guard let pixels = rgba, w > 0, h > 0 else { return nil }

        let width = Int(w)

        let height = Int(h)

        guard let provider = CGDataProvider(dataInfo: nil, data: pixels, size: width * height * 4,

                                            releaseData: { _, ptr, _ in free(UnsafeMutableRawPointer(mutating: ptr)) }) else {

            free(pixels)

            return nil

        }

        guard let cg = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,

                               bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),

                               bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),

                               provider: provider, decode: nil, shouldInterpolate: false,

                               intent: .defaultIntent) else { return nil }

        return UIImage(cgImage: cg)

        #else

        return nil

        #endif

    }


    private static func downsample(_ data: Data, maxPixel: CGFloat) -> UIImage? {

        let srcOpts = [kCGImageSourceShouldCache: false] as CFDictionary

        guard let src = CGImageSourceCreateWithData(data as CFData, srcOpts) else { return nil }

        let opts = [

            kCGImageSourceCreateThumbnailFromImageAlways: true,

            kCGImageSourceShouldCacheImmediately: true,

            kCGImageSourceCreateThumbnailWithTransform: true,

            kCGImageSourceThumbnailMaxPixelSize: maxPixel

        ] as CFDictionary

        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts) else { return nil }

        return UIImage(cgImage: cg)

    }

}

