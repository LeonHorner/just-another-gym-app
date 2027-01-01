import GymCore
import SwiftUI

/// Fills its frame with the part of a photo that `crop` chooses.
struct CroppedImage: View {
    let image: UIImage
    let crop: ImageCrop

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            if size.width > 0, size.height > 0, image.size.width > 0, image.size.height > 0 {
                let area = crop.visibleArea(
                    imageAspectRatio: image.size.width / image.size.height,
                    frameAspectRatio: size.width / size.height
                )
                let width = size.width / area.width
                let height = size.height / area.height
                Image(uiImage: image)
                    .resizable()
                    .frame(width: width, height: height)
                    .offset(x: -area.x * width, y: -area.y * height)
                    .frame(width: size.width, height: size.height, alignment: .topLeading)
                    .clipped()
            }
        }
    }
}

/// The main image of a variant, read from the device. Fills its frame.
struct MainImageView: View {
    let mainImage: MainImage
    /// Longer side of the frame, which decides in which size the photo is read.
    let maximumSide: CGFloat
    @Environment(\.displayScale) private var displayScale
    @State private var preview: MediaPreview?
    @State private var isLoaded = false

    private struct Request: Equatable {
        let filename: String
        let pixelSize: Int
    }

    private var request: Request {
        // Twice the side, because the shorter side of a wide photo has to fill the frame.
        let pixelSize = maximumSide * displayScale * 2 * mainImage.crop.zoom
        return Request(filename: mainImage.filename, pixelSize: Int(min(pixelSize, 2400)))
    }

    var body: some View {
        ZStack {
            Color(.tertiarySystemFill)
            if let preview {
                CroppedImage(image: preview.image, crop: mainImage.crop)
            } else if isLoaded {
                Image(systemName: "photo.badge.exclamationmark")
                    .foregroundStyle(.secondaryText)
            }
        }
        .task(id: request) {
            preview = await MediaPreview.load(
                VariantMediaFile(stored: request.filename),
                maximumPixelSize: request.pixelSize
            )
            isLoaded = true
        }
    }
}

/// Small main image next to the name of a variant or exercise, which says everything a screen reader needs.
struct MainImageThumbnail: View {
    let mainImage: MainImage
    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 46

    var body: some View {
        let side = min(side, 80)
        MainImageView(mainImage: mainImage, maximumSide: side)
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: side * 0.25, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// A variant with its main image, as shown large at the top of the details.
struct MainImageBannerItem: Identifiable, Equatable {
    /// The id of the variant.
    let id: UUID
    let title: String
    let mainImage: MainImage
}

/// The main images of variants in large. Swiping leads to the next variant, a tap opens the whole photo.
struct MainImageBanner: View {
    static let aspectRatio: CGFloat = 1.6

    let items: [MainImageBannerItem]
    @State private var shownId: UUID?
    @State private var opened: VariantMediaFile?

    private var shown: MainImageBannerItem? {
        items.first { $0.id == shownId } ?? items.first
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 0) {
                ForEach(items) { item in
                    page(item)
                        .containerRelativeFrame(.horizontal)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $shownId)
        .scrollDisabled(items.count < 2)
        .aspectRatio(Self.aspectRatio, contentMode: .fit)
        .overlay(alignment: .bottomTrailing) {
            if items.count > 1 {
                pageDots
            }
        }
        .fullScreenCover(item: $opened) { file in
            VariantMediaViewer(files: [file], initial: file)
        }
    }

    private func page(_ item: MainImageBannerItem) -> some View {
        Button {
            opened = VariantMediaFile(stored: item.mainImage.filename)
        } label: {
            MainImageView(mainImage: item.mainImage, maximumSide: 400)
                .overlay(alignment: .bottomLeading) {
                    Text(item.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)
                        .foregroundStyle(.white)
                        .padding(.leading, 16)
                        .padding(.trailing, items.count > 1 ? 72 : 16)
                        .padding(.top, 28)
                        .padding(.bottom, 12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            LinearGradient(
                                colors: [.clear, .black.opacity(0.75)],
                                startPoint: .top,
                                endPoint: .center
                            )
                        )
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(appLocalized: "Main image of \(item.title)"))
    }

    private var pageDots: some View {
        HStack(spacing: 6) {
            ForEach(items) { item in
                Circle()
                    .fill(.white.opacity(item.id == shown?.id ? 1 : 0.45))
                    .frame(width: 7, height: 7)
            }
        }
        .padding(.trailing, 16)
        .padding(.bottom, 18)
        // Each page names its variant.
        .accessibilityHidden(true)
    }
}
