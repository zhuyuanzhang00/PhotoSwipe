import Photos
import UIKit

enum DuplicateMatch {
    static let hashBits = 64
    /// 6 differing bits is a 90.6% match. 7 bits falls to 89.1%.
    static let maxDistance = 6

    static func distance(_ a: UInt64, _ b: UInt64) -> Int {
        (a ^ b).nonzeroBitCount
    }

    static func label(worstDistance: Int) -> String {
        if worstDistance <= 0 { return "Identical" }
        let tenths = (hashBits - worstDistance) * 1000 / hashBits
        return "\(tenths / 10).\(tenths % 10)% match"
    }
}

struct DuplicatePhoto: Identifiable, Sendable {
    let item: PhotoItem
    let hash: UInt64
    var id: String { item.id }
}

struct DuplicateGroup: Identifiable, Sendable {
    let id: String
    let photos: [DuplicatePhoto]
    let keeperID: String
}

enum DuplicateScanner {
    static func scan(progress: @escaping @Sendable (Int, Int) -> Void) async -> [DuplicateGroup] {
        let photos = PhotoLibraryService.fetchAllImages()
        progress(0, photos.count)
        guard !photos.isEmpty else { return [] }

        let manager = PHImageManager.default()
        let requestOptions = thumbnailOptions()
        let renderer = hashRenderer()
        var indexed: [(item: PhotoItem, hash: UInt64)] = []
        indexed.reserveCapacity(photos.count)

        for (offset, photo) in photos.enumerated() {
            if Task.isCancelled { return [] }
            autoreleasepool {
                if let image = thumbnail(for: photo.asset, manager: manager, options: requestOptions),
                   let hash = hash(of: image, renderer: renderer) {
                    indexed.append((photo, hash))
                }
            }
            if offset % 24 == 0 || offset == photos.count - 1 {
                progress(offset + 1, photos.count)
            }
        }

        if Task.isCancelled { return [] }
        return cluster(indexed)
    }

    private static func cluster(_ indexed: [(item: PhotoItem, hash: UInt64)]) -> [DuplicateGroup] {
        let count = indexed.count
        var adjacency = Array(repeating: [Int](), count: count)
        var tree = BKTree()

        for index in 0..<count {
            var seen: Set<Int> = []
            for hit in tree.neighbors(of: indexed[index].hash, within: DuplicateMatch.maxDistance) {
                guard seen.insert(hit).inserted else { continue }
                adjacency[index].append(hit)
                adjacency[hit].append(index)
            }
            tree.insert(index, indexed[index].hash)
        }

        var used = [Bool](repeating: false, count: count)
        let order = adjacency.indices.sorted { adjacency[$0].count > adjacency[$1].count }
        var groups: [DuplicateGroup] = []

        for seed in order {
            if used[seed] { continue }
            var members = [seed]
            for neighbor in adjacency[seed] where !used[neighbor] {
                members.append(neighbor)
            }
            guard members.count > 1 else { continue }
            for member in members { used[member] = true }

            let keeper = preferredKeeper(in: members, indexed: indexed)
            let ordered = members.sorted { lhs, rhs in
                let left = indexed[lhs].item
                let right = indexed[rhs].item
                let leftDate = left.creationDate ?? .distantPast
                let rightDate = right.creationDate ?? .distantPast
                if leftDate != rightDate { return leftDate < rightDate }
                return left.id < right.id
            }

            let photos = ordered.map { DuplicatePhoto(item: indexed[$0].item, hash: indexed[$0].hash) }
            groups.append(
                DuplicateGroup(
                    id: indexed[ordered[0]].item.id,
                    photos: photos,
                    keeperID: indexed[keeper].item.id
                )
            )
        }

        groups.sort { lhs, rhs in
            if lhs.photos.count != rhs.photos.count { return lhs.photos.count > rhs.photos.count }
            let left = lhs.photos[0].item.creationDate ?? .distantPast
            let right = rhs.photos[0].item.creationDate ?? .distantPast
            return left > right
        }
        return groups
    }

    /// Sharpest photo that still matches every other photo in the set. The seed always qualifies.
    private static func preferredKeeper(
        in members: [Int],
        indexed: [(item: PhotoItem, hash: UInt64)]
    ) -> Int {
        members.max { lhs, rhs in
            let leftCovers = coversAll(lhs, members: members, indexed: indexed)
            let rightCovers = coversAll(rhs, members: members, indexed: indexed)
            if leftCovers != rightCovers { return rightCovers }
            let leftPixels = pixelCount(indexed[lhs].item)
            let rightPixels = pixelCount(indexed[rhs].item)
            if leftPixels != rightPixels { return leftPixels < rightPixels }
            let leftDate = indexed[lhs].item.creationDate ?? .distantFuture
            let rightDate = indexed[rhs].item.creationDate ?? .distantFuture
            if leftDate != rightDate { return leftDate > rightDate }
            return indexed[lhs].item.id > indexed[rhs].item.id
        } ?? members[0]
    }

    private static func coversAll(
        _ candidate: Int,
        members: [Int],
        indexed: [(item: PhotoItem, hash: UInt64)]
    ) -> Bool {
        let hash = indexed[candidate].hash
        return members.allSatisfy {
            DuplicateMatch.distance(hash, indexed[$0].hash) <= DuplicateMatch.maxDistance
        }
    }

    private static func pixelCount(_ item: PhotoItem) -> Int64 {
        Int64(item.asset.pixelWidth) * Int64(item.asset.pixelHeight)
    }

    private static func thumbnailOptions() -> PHImageRequestOptions {
        let options = PHImageRequestOptions()
        options.deliveryMode = .fastFormat
        options.resizeMode = .fast
        options.isSynchronous = true
        options.isNetworkAccessAllowed = false
        return options
    }

    private static func thumbnail(
        for asset: PHAsset,
        manager: PHImageManager,
        options: PHImageRequestOptions
    ) -> UIImage? {
        var image: UIImage?
        manager.requestImage(
            for: asset,
            targetSize: CGSize(width: 36, height: 36),
            contentMode: .aspectFit,
            options: options
        ) { result, _ in
            image = result
        }
        return image
    }

    private static func hashRenderer() -> UIGraphicsImageRenderer {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: 9, height: 8), format: format)
    }

    /// 64-bit difference hash. Each bit compares a pixel with the one to its right.
    private static func hash(of image: UIImage, renderer: UIGraphicsImageRenderer) -> UInt64? {
        let width = 9
        let height = 8
        let rendered = renderer.image { _ in
            image.draw(in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        guard let cgImage = rendered.cgImage else { return nil }

        var pixels = [UInt8](repeating: 0, count: width * height)
        let drew = pixels.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(
                data: raw.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return false }
            context.interpolationQuality = .none
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drew else { return nil }

        var hash: UInt64 = 0
        var bit: UInt64 = 0
        for y in 0..<height {
            let row = y * width
            for x in 0..<(width - 1) {
                if pixels[row + x] > pixels[row + x + 1] {
                    hash |= UInt64(1) << bit
                }
                bit += 1
            }
        }
        return hash
    }
}

private struct BKTree {
    private final class Node {
        let index: Int
        let hash: UInt64
        var children: [Int: Node] = [:]

        init(index: Int, hash: UInt64) {
            self.index = index
            self.hash = hash
        }
    }

    private var root: Node?

    mutating func insert(_ index: Int, _ hash: UInt64) {
        guard let root else {
            root = Node(index: index, hash: hash)
            return
        }

        var node = root
        while true {
            let distance = DuplicateMatch.distance(node.hash, hash)
            if let child = node.children[distance] {
                node = child
            } else {
                node.children[distance] = Node(index: index, hash: hash)
                return
            }
        }
    }

    func neighbors(of hash: UInt64, within radius: Int) -> [Int] {
        guard let root else { return [] }
        var found: [Int] = []
        var stack = [root]
        while let node = stack.popLast() {
            let distance = DuplicateMatch.distance(node.hash, hash)
            if distance <= radius {
                found.append(node.index)
            }
            let lower = distance - radius
            let upper = distance + radius
            for (edge, child) in node.children where edge >= lower && edge <= upper {
                stack.append(child)
            }
        }
        return found
    }
}
