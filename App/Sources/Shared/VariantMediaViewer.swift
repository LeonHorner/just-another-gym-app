import AVKit
import SwiftUI

/// Shows photos and videos in full size. Swiping leads to the next one.
struct VariantMediaViewer: View {
    @Environment(\.dismiss) private var dismiss

    let files: [VariantMediaFile]
    let initial: VariantMediaFile
    @State private var shownId: String

    init(files: [VariantMediaFile], initial: VariantMediaFile) {
        self.files = files
        self.initial = initial
        _shownId = State(initialValue: initial.id)
    }

    private var number: Int {
        (files.firstIndex { $0.id == shownId } ?? 0) + 1
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                TabView(selection: $shownId) {
                    ForEach(Array(files.enumerated()), id: \.element.id) { index, file in
                        MediaPage(
                            file: file,
                            label: file.label(number: index + 1, of: files.count),
                            isShown: file.id == shownId,
                            // The tap on its preview already asked for the video.
                            startsPlaying: file == initial
                        )
                        .tag(file.id)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                if files.count > 1 {
                    pageDots
                }
            }
            .background(.black)
            .navigationTitle(
                files.count > 1 ? String(appLocalized: "\(number) of \(files.count)") : ""
            )
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(appLocalized: "Close"), systemImage: "xmark") {
                        dismiss()
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            // Music from other apps keeps playing during the workout.
            try? AVAudioSession.sharedInstance().setCategory(.ambient)
        }
    }

    /// Below the page, because the dots of the system would cover the time bar of a video and take its touches.
    private var pageDots: some View {
        HStack(spacing: 8) {
            ForEach(files) { file in
                Circle()
                    .fill(.white.opacity(file.id == shownId ? 1 : 0.4))
                    .frame(width: 8, height: 8)
            }
        }
        .padding(.vertical, 14)
        // The title already says which file is shown.
        .accessibilityHidden(true)
    }
}

private struct MediaPage: View {
    let file: VariantMediaFile
    let label: String
    let isShown: Bool
    let startsPlaying: Bool

    @State private var preview: MediaPreview?
    @State private var isLoaded = false
    @State private var player: AVPlayer?

    var body: some View {
        ZStack {
            Color.black
            if let preview {
                if let player {
                    VideoPlayer(player: player)
                } else if !file.isVideo {
                    ZoomableImage(image: preview.image, isShown: isShown)
                        .accessibilityElement()
                        .accessibilityLabel(label)
                        .accessibilityAddTraits(.isImage)
                }
            } else if isLoaded {
                ContentUnavailableView(
                    String(appLocalized: "This file cannot be shown."),
                    systemImage: file.isVideo ? "video.slash" : "photo.badge.exclamationmark"
                )
            } else {
                ProgressView()
            }
        }
        .task(id: file) {
            preview = await MediaPreview.load(file, maximumPixelSize: 3000)
            isLoaded = true
            guard preview != nil, file.isVideo, let url = file.url else { return }
            let player = AVPlayer(url: url)
            self.player = player
            if isShown, startsPlaying {
                player.play()
            }
        }
        .onChange(of: isShown) { _, isShown in
            if !isShown {
                player?.pause()
            }
        }
        .onDisappear {
            player?.pause()
        }
    }
}

/// A photo that is enlarged by pinching or a double tap. SwiftUI has no view that zooms and scrolls.
private struct ZoomableImage: UIViewRepresentable {
    let image: UIImage
    /// Leaving the page returns to the whole photo.
    let isShown: Bool

    func makeUIView(context: Context) -> ZoomingScrollView {
        ZoomingScrollView(image: image)
    }

    func updateUIView(_ view: ZoomingScrollView, context: Context) {
        if !isShown, view.zoomScale != 1 {
            view.setZoomScale(1, animated: false)
        }
    }
}

private final class ZoomingScrollView: UIScrollView, UIScrollViewDelegate {
    private let imageView: UIImageView

    init(image: UIImage) {
        imageView = UIImageView(image: image)
        super.init(frame: .zero)
        imageView.contentMode = .scaleAspectFit
        addSubview(imageView)
        delegate = self
        maximumZoomScale = 4
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(toggleZoom))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if zoomScale == 1, imageView.frame.size != bounds.size {
            imageView.frame = CGRect(origin: .zero, size: bounds.size)
            contentSize = bounds.size
        }
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        imageView
    }

    @objc private func toggleZoom(_ recognizer: UITapGestureRecognizer) {
        guard zoomScale == 1 else {
            setZoomScale(1, animated: true)
            return
        }
        let center = recognizer.location(in: imageView)
        let size = CGSize(width: bounds.width / 2.5, height: bounds.height / 2.5)
        let origin = CGPoint(x: center.x - size.width / 2, y: center.y - size.height / 2)
        zoom(to: CGRect(origin: origin, size: size), animated: true)
    }
}
