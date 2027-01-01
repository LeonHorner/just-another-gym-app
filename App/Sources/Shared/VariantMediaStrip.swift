import SwiftUI

/// The photos and videos of a variant as a row of previews. A tap opens them in full size.
struct VariantMediaStrip: View {
    /// The accent color of the light appearance: the white star needs it in the dark one as well.
    private static let mainImageColor = Color(red: 0, green: 0.341, blue: 0.851)

    let files: [VariantMediaFile]
    /// Shows a delete button on every preview.
    var onDelete: ((String) -> Void)?
    /// Marks the main image, if `onToggleMainImage` is set.
    var mainImageFilename: String?
    /// Shows a button on every photo that makes it the main image or takes that back.
    var onToggleMainImage: ((String) -> Void)?

    @State private var opened: VariantMediaFile?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(Array(files.enumerated()), id: \.element.id) { index, file in
                    let label = file.label(number: index + 1, of: files.count)
                    Button {
                        opened = file
                    } label: {
                        MediaThumbnail(file: file, label: label)
                    }
                    .overlay(alignment: .topTrailing) {
                        if let onDelete {
                            deleteButton(label: label) { onDelete(file.filename) }
                        }
                    }
                    .overlay(alignment: .bottomLeading) {
                        if let onToggleMainImage, !file.isVideo {
                            mainImageButton(
                                label: label,
                                isMainImage: file.filename == mainImageFilename
                            ) {
                                onToggleMainImage(file.filename)
                            }
                        }
                    }
                }
            }
            // Each button of a form row reacts on its own.
            .buttonStyle(.plain)
            .padding(.vertical, 4)
        }
        .fullScreenCover(item: $opened) { file in
            VariantMediaViewer(files: files, initial: file)
        }
    }

    private func mainImageButton(
        label: String,
        isMainImage: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: isMainImage ? "star.fill" : "star")
                .font(.footnote.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(
                    isMainImage
                        ? AnyShapeStyle(Self.mainImageColor) : AnyShapeStyle(.black.opacity(0.65)),
                    in: Circle()
                )
                .padding([.leading, .bottom], 5)
                .frame(width: 48, height: 48, alignment: .bottomLeading)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(String(appLocalized: "Main image"))
        .accessibilityValue(label)
        .accessibilityAddTraits(isMainImage ? .isSelected : [])
    }

    private func deleteButton(label: String, action: @escaping () -> Void) -> some View {
        Button(role: .destructive, action: action) {
            Image(systemName: "xmark.circle.fill")
                .font(.title2)
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, .red)
                .frame(width: 44, height: 44, alignment: .topTrailing)
                .padding([.top, .trailing], 4)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(String(appLocalized: "Delete attachment"))
        .accessibilityValue(label)
    }
}

private struct MediaThumbnail: View {
    private static let side: CGFloat = 96

    let file: VariantMediaFile
    let label: String
    @Environment(\.displayScale) private var displayScale
    @State private var preview: MediaPreview?
    @State private var isLoaded = false

    var body: some View {
        ZStack {
            Color(.tertiarySystemFill)
            if let preview {
                Image(uiImage: preview.image)
                    .resizable()
                    .scaledToFill()
            } else if isLoaded {
                Image(systemName: file.isVideo ? "video.slash" : "photo.badge.exclamationmark")
                    .font(.title2)
                    .foregroundStyle(.secondaryText)
            }
            if file.isVideo, preview != nil {
                Image(systemName: "play.fill")
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(.black.opacity(0.65), in: Circle())
            }
        }
        .frame(width: Self.side, height: Self.side)
        .overlay(alignment: .bottomTrailing) {
            if let duration = preview?.formattedDuration {
                Text(verbatim: duration)
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                    // The preview keeps its size, so the largest fonts would cover it.
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 6))
                    .padding(6)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(preview?.formattedDuration ?? "")
        .task(id: file) {
            // Twice the side, because the shorter side of a wide picture has to fill the preview.
            preview = await MediaPreview.load(
                file,
                maximumPixelSize: Int(Self.side * displayScale * 2)
            )
            isLoaded = true
        }
    }
}
