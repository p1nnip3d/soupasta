import CoreImage
import ImageIO
import UIKit
import Vision

enum DishCutout {
    static func png(_ data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 512,
              ] as CFDictionary) else { return nil }
        guard let cutout = solidBackgroundCutout(image) ?? foregroundMask(image) else { return nil }
        return UIImage(cgImage: cutout).pngData()
    }

    private static func solidBackgroundCutout(_ image: CGImage) -> CGImage? {
        let width = image.width
        let height = image.height
        let count = width * height
        guard width >= 8, height >= 8,
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let corners = [0, width - 1, count - width, count - 1]
        if !corners.contains(where: { pixels[$0 * 4 + 3] < 80 }) {
            func distance(_ a: Int, _ b: Int) -> Int {
                max(abs(Int(pixels[a * 4]) - Int(pixels[b * 4])),
                    abs(Int(pixels[a * 4 + 1]) - Int(pixels[b * 4 + 1])),
                    abs(Int(pixels[a * 4 + 2]) - Int(pixels[b * 4 + 2])))
            }
            guard let reference = corners.first(where: { a in
                corners.filter { distance(a, $0) <= 20 }.count >= 3
            }) else { return nil }
            var visited = [Bool](repeating: false, count: count)
            var queue = [Int]()
            queue.reserveCapacity(count)
            func enqueue(_ index: Int) {
                guard !visited[index] else { return }
                visited[index] = true
                if distance(index, reference) <= 36 { queue.append(index) }
            }
            for x in 0..<width {
                enqueue(x)
                enqueue(count - width + x)
            }
            for y in 0..<height {
                enqueue(y * width)
                enqueue(y * width + width - 1)
            }
            var head = 0
            while head < queue.count {
                let index = queue[head]
                head += 1
                let x = index % width
                if x > 0 { enqueue(index - 1) }
                if x + 1 < width { enqueue(index + 1) }
                if index >= width { enqueue(index - width) }
                if index + width < count { enqueue(index + width) }
            }
            guard queue.count * 100 >= count * 14, queue.count * 100 <= count * 95 else { return nil }
            for index in queue {
                let offset = index * 4
                pixels[offset] = 0
                pixels[offset + 1] = 0
                pixels[offset + 2] = 0
                pixels[offset + 3] = 0
            }
        }

        var left = width, right = -1, top = height, bottom = -1
        for index in 0..<count where pixels[index * 4 + 3] >= 80 {
            let x = index % width, y = index / width
            left = min(left, x)
            right = max(right, x)
            top = min(top, y)
            bottom = max(bottom, y)
        }
        guard right - left > width / 8, bottom - top > height / 8 else { return nil }
        return context.makeImage()?.cropping(to: CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1))
    }

    private static func foregroundMask(_ image: CGImage) -> CGImage? {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: image)
        guard (try? handler.perform([request])) != nil,
              let result = request.results?.first, !result.allInstances.isEmpty,
              let pixels = try? result.generateMaskedImage(ofInstances: result.allInstances, from: handler,
                                                            croppedToInstancesExtent: true) else { return nil }
        let masked = CIImage(cvPixelBuffer: pixels)
        return CIContext().createCGImage(masked, from: masked.extent)
    }
}
