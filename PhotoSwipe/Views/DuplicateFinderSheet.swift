import Photos
import SwiftUI

struct DuplicateFinderSheet: View {
    var onDeleted: (Set<String>) -> Void = { _ in }

    @State private var model = DuplicateFinderModel()
    @State private var loader = PhotoImageLoader()
    @State private var pendingDelete: DuplicateDeleteRequest?
    @Environment(\.dismiss) private var dismiss

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 3)

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                content
            }
            .navigationTitle("Duplicates")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .disabled(model.isDeleting)
                }
            }
            .safeAreaInset(edge: .bottom) {
                if model.phase == .ready, model.groups.count > 1, model.extraCount > 0 {
                    deleteAllBar
                }
            }
            .alert(
                deleteTitle,
                isPresented: Binding(
                    get: { pendingDelete != nil },
                    set: { if !$0 { pendingDelete = nil } }
                ),
                presenting: pendingDelete
            ) { request in
                Button("Delete", role: .destructive) {
                    Task {
                        let deleted = await model.delete(request)
                        if !deleted.isEmpty {
                            onDeleted(deleted)
                        }
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: { request in
                Text(deleteMessage(for: request))
            }
            .overlay(alignment: .top) {
                if let toast = model.toastMessage {
                    ToastBanner(message: toast)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .padding(.top, 8)
                }
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.86), value: model.toastMessage)
        }
        .preferredColorScheme(.dark)
        .interactiveDismissDisabled(model.isDeleting)
        .task { await model.scan() }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .scanning:
            scanningView
        case .ready where model.groups.isEmpty:
            emptyView
        case .ready:
            resultsView
        }
    }

    private var scanningView: some View {
        VStack(spacing: 18) {
            if model.libraryCount == 0 {
                ProgressView()
                    .tint(.white)
                    .scaleEffect(1.15)
                Text("Looking through your library…")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
            } else {
                ProgressView(value: Double(model.scanned), total: Double(model.libraryCount))
                    .tint(.white)
                    .padding(.horizontal, 48)
                Text("Checked \(model.scanned) of \(model.libraryCount)")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
                    .monospacedDigit()
            }
            Text("On-device photos that match more than 90% are grouped together.")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.5))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 36)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyView: some View {
        VStack(spacing: 16) {
            Image(systemName: "square.on.square.dashed")
                .font(.system(size: 56, weight: .light))
                .foregroundStyle(.white.opacity(0.9))
            Text(model.libraryCount == 0 ? "No photos to compare" : "No duplicates found")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.white)
            Text(emptyCopy)
                .font(.body)
                .foregroundStyle(.white.opacity(0.7))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyCopy: String {
        if model.libraryCount == 0 {
            return "PhotoSwipe didn't find any photos in your library."
        }
        return "Nothing in your library matches another photo by more than 90%."
    }

    private var resultsView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("Select one photo to keep in each set. The rest can be deleted.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.68))

                if let errorMessage = model.errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }

                ForEach(model.groups) { group in
                    groupCard(group)
                }
            }
            .padding(20)
        }
    }

    private func groupCard(_ group: DuplicateGroup) -> some View {
        let keeperID = model.keepers[group.id] ?? group.keeperID
        let extraCount = group.photos.count - 1
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("\(group.photos.count) photos")
                    .font(.headline)
                    .foregroundStyle(.white)
                Spacer()
                Text(model.similarityLabel(for: group))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.65))
            }

            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(group.photos) { photo in
                    let isKeeper = photo.id == keeperID
                    Button {
                        model.keep(photo.id, in: group.id)
                    } label: {
                        PhotoThumbnailView(asset: photo.item.asset, loader: loader)
                            .aspectRatio(1, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(.white, lineWidth: isKeeper ? 2.5 : 0)
                            }
                            .overlay(alignment: .topTrailing) {
                                if isKeeper {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.title3)
                                        .symbolRenderingMode(.palette)
                                        .foregroundStyle(.black, .white)
                                        .padding(6)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .disabled(model.isDeleting)
                    .accessibilityLabel(isKeeper ? "Selected to keep" : "Keep this photo")
                    .accessibilityAddTraits(isKeeper ? .isSelected : AccessibilityTraits())
                }
            }

            Button {
                pendingDelete = .group(group.id)
            } label: {
                Text("Delete the rest · \(extraCount)")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
            .disabled(model.isDeleting || extraCount == 0)
        }
    }

    private var deleteAllBar: some View {
        Button {
            pendingDelete = .all
        } label: {
            Group {
                if model.isDeleting {
                    ProgressView()
                        .tint(.white)
                } else {
                    Text("Delete extras in every set · \(model.extraCount)")
                        .fontWeight(.semibold)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
        }
        .buttonStyle(.borderedProminent)
        .tint(.red)
        .disabled(model.isDeleting)
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .background(Color.black)
    }

    private var deleteTitle: String {
        let count = pendingDelete.map { model.doomedPhotos(for: $0).count } ?? 0
        return count == 1 ? "Delete 1 photo?" : "Delete \(count) photos?"
    }

    private func deleteMessage(for request: DuplicateDeleteRequest) -> String {
        switch request {
        case .all:
            "The photo you chose in each set stays in your library. The others move to Recently Deleted for 30 days."
        case .group:
            "The photo you chose to keep stays in your library. The others move to Recently Deleted for 30 days."
        }
    }
}

struct CircleIconButton: View {
    let systemName: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(.white.opacity(0.12), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
