import GymCore
import SwiftUI

/// Chooses which part of the main image is shown. The photo itself is not changed.
struct MainImageCropView: View {
    private static let step = 0.1

    @Environment(\.dismiss) private var dismiss
    let filename: String
    let onSave: (ImageCrop) -> Void

    @State private var crop: ImageCrop
    @State private var image: UIImage?
    @State private var isLoaded = false
    /// What the running gestures have changed so far, so that each event only adds the difference.
    @State private var appliedTranslation = CGSize.zero
    @State private var appliedMagnification = 1.0
    // Unlike `onEnded`, these also reset when the system cancels a gesture.
    @GestureState private var isDragging = false
    @GestureState private var isPinching = false

    init(mainImage: MainImage, onSave: @escaping (ImageCrop) -> Void) {
        filename = mainImage.filename
        self.onSave = onSave
        _crop = State(initialValue: mainImage.crop)
    }

    private var imageAspectRatio: Double {
        guard let size = image?.size, size.width > 0, size.height > 0 else { return 1 }
        return size.width / size.height
    }

    var body: some View {
        NavigationStack {
            Group {
                if let image {
                    editor(image)
                } else if isLoaded {
                    ContentUnavailableView(
                        String(appLocalized: "The photo cannot be shown"),
                        systemImage: "photo.badge.exclamationmark"
                    )
                } else {
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(.systemGroupedBackground))
            .navigationTitle(String(appLocalized: "Image section"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(appLocalized: "Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(appLocalized: "Done")) {
                        onSave(crop)
                        dismiss()
                    }
                    .disabled(image == nil)
                }
            }
        }
        .task {
            image = await MediaPreview.load(
                VariantMediaFile(stored: filename),
                maximumPixelSize: 2400
            )?.image
            isLoaded = true
        }
    }

    private func editor(_ image: UIImage) -> some View {
        VStack(spacing: 0) {
            GeometryReader { proxy in
                cropArea(image, in: proxy.size)
            }
            .frame(minHeight: 200, maxHeight: 400)
            ScrollView {
                VStack(spacing: 16) {
                    zoomSlider
                    Text(String(appLocalized: "Pinch to zoom, drag to move."))
                        .font(.footnote)
                        .foregroundStyle(.secondaryText)
                    preview(image)
                    Button(String(appLocalized: "Reset")) {
                        crop = ImageCrop()
                    }
                    .frame(minHeight: 44)
                    .disabled(crop == ImageCrop())
                }
                .padding()
            }
        }
    }

    private func cropArea(_ image: UIImage, in size: CGSize) -> some View {
        let side = max(min(size.width, size.height) - 32, 1)
        let area = crop.visibleArea(imageAspectRatio: imageAspectRatio, frameAspectRatio: 1)
        let frame = RoundedRectangle(cornerRadius: side * 0.25, style: .continuous)
        return Image(uiImage: image)
            .resizable()
            .frame(width: side / area.width, height: side / area.height)
            .offset(
                x: (0.5 - area.x - area.width / 2) * side / area.width,
                y: (0.5 - area.y - area.height / 2) * side / area.height
            )
            .frame(width: size.width, height: size.height)
            .overlay {
                Color.black.opacity(0.6)
                    .overlay { frame.frame(width: side, height: side).blendMode(.destinationOut) }
                    .compositingGroup()
            }
            .overlay { frame.stroke(.white, lineWidth: 2).frame(width: side, height: side) }
            .background(.black)
            .clipped()
            .contentShape(Rectangle())
            .gesture(dragGesture(side: side).simultaneously(with: pinchGesture))
            .onChange(of: isDragging) { appliedTranslation = .zero }
            .onChange(of: isPinching) { appliedMagnification = 1 }
            .accessibilityElement()
            .accessibilityLabel(String(appLocalized: "Image section"))
            .accessibilityAddTraits(.isImage)
            .accessibilityAction(named: String(appLocalized: "Show more of the left")) {
                adjust(draggedX: Self.step)
            }
            .accessibilityAction(named: String(appLocalized: "Show more of the right")) {
                adjust(draggedX: -Self.step)
            }
            .accessibilityAction(named: String(appLocalized: "Show more of the top")) {
                adjust(draggedY: Self.step)
            }
            .accessibilityAction(named: String(appLocalized: "Show more of the bottom")) {
                adjust(draggedY: -Self.step)
            }
    }

    private func dragGesture(side: CGFloat) -> some Gesture {
        DragGesture()
            .updating($isDragging) { _, isDragging, _ in isDragging = true }
            .onChanged { value in
                adjust(
                    draggedX: (value.translation.width - appliedTranslation.width) / side,
                    draggedY: (value.translation.height - appliedTranslation.height) / side
                )
                appliedTranslation = value.translation
            }
    }

    private var pinchGesture: some Gesture {
        MagnifyGesture()
            .updating($isPinching) { _, isPinching, _ in isPinching = true }
            .onChanged { value in
                adjust(zoom: crop.zoom * value.magnification / appliedMagnification)
                appliedMagnification = value.magnification
            }
    }

    private func adjust(zoom: Double? = nil, draggedX: Double = 0, draggedY: Double = 0) {
        crop = crop.adjusted(
            zoom: zoom ?? crop.zoom,
            draggedX: draggedX,
            draggedY: draggedY,
            imageAspectRatio: imageAspectRatio
        )
    }

    private var zoomSlider: some View {
        Slider(
            value: Binding(get: { crop.zoom }, set: { adjust(zoom: $0) }),
            in: ImageCrop.zoomRange
        ) {
            Text(String(appLocalized: "Zoom"))
        } minimumValueLabel: {
            Image(systemName: "minus.magnifyingglass").accessibilityHidden(true)
        } maximumValueLabel: {
            Image(systemName: "plus.magnifyingglass").accessibilityHidden(true)
        }
        .accessibilityValue(crop.zoom.formatted(.percent.precision(.fractionLength(0))))
    }

    private func preview(_ image: UIImage) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(appLocalized: "Preview"))
                .font(.subheadline.weight(.semibold))
            HStack(spacing: 18) {
                CroppedImage(image: image, crop: crop)
                    .frame(width: 54, height: 54)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                CroppedImage(image: image, crop: crop)
                    .aspectRatio(MainImageBanner.aspectRatio, contentMode: .fit)
                    .frame(maxWidth: 200)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            Color(.secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
    }
}
