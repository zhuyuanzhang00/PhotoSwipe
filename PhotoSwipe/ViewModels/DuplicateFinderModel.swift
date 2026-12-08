import Foundation
import Photos

enum DuplicateScanPhase: Equatable {
    case scanning
    case ready
}

enum DuplicateDeleteRequest: Identifiable, Equatable {
    case group(String)
    case all

    var id: String {
        switch self {
        case .group(let groupID): "group:\(groupID)"
        case .all: "all"
        }
    }
}

@Observable
@MainActor
final class DuplicateFinderModel {
    var phase: DuplicateScanPhase = .scanning
    var scanned = 0
    var libraryCount = 0
    var groups: [DuplicateGroup] = []
    var keepers: [String: String] = [:]
    var isDeleting = false
    var errorMessage: String?
    var toastMessage: String?

    var extraCount: Int {
        groups.reduce(0) { $0 + extras(in: $1).count }
    }

    func scan() async {
        guard phase == .scanning, !isScanRunning else { return }
        isScanRunning = true
        defer { isScanRunning = false }

        let (stream, continuation) = AsyncStream.makeStream(of: ScanEvent.self)
        let worker = Task.detached(priority: .userInitiated) {
            let groups = await DuplicateScanner.scan { done, total in
                continuation.yield(.progress(done, total))
            }
            if !Task.isCancelled {
                continuation.yield(.finished(groups))
            }
            continuation.finish()
        }

        await withTaskCancellationHandler {
            for await event in stream {
                if Task.isCancelled { break }
                switch event {
                case let .progress(done, total):
                    scanned = done
                    libraryCount = total
                case let .finished(found):
                    apply(found)
                }
            }
            worker.cancel()
        } onCancel: {
            worker.cancel()
        }
    }

    func keep(_ photoID: String, in groupID: String) {
        guard !isDeleting else { return }
        keepers[groupID] = photoID
    }

    func extras(in group: DuplicateGroup) -> [PhotoItem] {
        let keeper = keepers[group.id] ?? group.keeperID
        return group.photos.filter { $0.id != keeper }.map(\.item)
    }

    func doomedPhotos(for request: DuplicateDeleteRequest) -> [PhotoItem] {
        switch request {
        case .group(let groupID):
            guard let group = groups.first(where: { $0.id == groupID }) else { return [] }
            return extras(in: group)
        case .all:
            return groups.flatMap { extras(in: $0) }
        }
    }

    @discardableResult
    func delete(_ request: DuplicateDeleteRequest) async -> Set<String> {
        let doomed = doomedPhotos(for: request)
        guard !doomed.isEmpty, !isDeleting else { return [] }

        isDeleting = true
        errorMessage = nil
        defer { isDeleting = false }

        let bytes = doomed.reduce(Int64(0)) { $0 + PhotoLibraryService.fileSize(of: $1.asset) }
        do {
            try await PhotoLibraryService.moveToTrash(doomed)
            let removed = Set(doomed.map(\.id))
            groups = groups.compactMap { group in
                let remaining = group.photos.filter { !removed.contains($0.id) }
                guard remaining.count > 1 else {
                    keepers.removeValue(forKey: group.id)
                    return nil
                }
                let keeper = keepers[group.id].flatMap { id in
                    remaining.contains { $0.id == id } ? id : nil
                } ?? remaining[0].id
                keepers[group.id] = keeper
                return DuplicateGroup(id: group.id, photos: remaining, keeperID: keeper)
            }
            showToast(deleted: doomed.count, bytes: bytes)
            return removed
        } catch {
            errorMessage = "Couldn't move these photos to Recently Deleted. Check Photos access and try again."
            return []
        }
    }

    func similarityLabel(for group: DuplicateGroup) -> String {
        let keeperID = keepers[group.id] ?? group.keeperID
        guard let keeper = group.photos.first(where: { $0.id == keeperID }) else { return "" }
        let worst = group.photos.map { DuplicateMatch.distance($0.hash, keeper.hash) }.max() ?? 0
        return DuplicateMatch.label(worstDistance: worst)
    }

    private var isScanRunning = false

    private func apply(_ found: [DuplicateGroup]) {
        groups = found
        keepers = Dictionary(uniqueKeysWithValues: found.map { ($0.id, $0.keeperID) })
        phase = .ready
    }

    private func showToast(deleted count: Int, bytes: Int64) {
        let photos = count == 1 ? "1 photo" : "\(count) photos"
        let message = bytes > 0
            ? "\(photos) deleted • \(PhotoLibraryService.formattedByteCount(bytes)) freed"
            : "\(photos) deleted"
        toastMessage = message
        Task {
            try? await Task.sleep(for: .seconds(3.2))
            if toastMessage == message {
                toastMessage = nil
            }
        }
    }
}

private enum ScanEvent: Sendable {
    case progress(Int, Int)
    case finished([DuplicateGroup])
}
