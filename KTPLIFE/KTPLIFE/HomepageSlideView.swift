import SwiftUI

struct HomepageSlideView: View {
    @Environment(\.displayScale) private var displayScale
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var thumbnailRepository: GalleryThumbnailRepository
    let slide: HomepageSlide
    let apiService: KTPAPIService
    let pageWidth: CGFloat
    let pageHeight: CGFloat
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let linkURL = slide.linkURL {
                Button { openURL(linkURL) } label: { slideContent }
                    .buttonStyle(.plain)
            } else {
                slideContent
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityLabel(accessibilityLabel)
        .task(id: imageRequestID) {
            await loadImage(forWidth: imagePointWidth, displayScale: imageDisplayScale)
        }
    }

    private var imageRequestID: String {
        let pixelWidth = Int((imagePointWidth * imageDisplayScale).rounded(.up))
        return "\(slide.id)-\(pixelWidth)"
    }

    private var imagePointWidth: CGFloat {
        let largestDimension = max(pageWidth, pageHeight)
        guard largestDimension.isFinite, largestDimension > 0 else { return 1 }
        return min(largestDimension, 4_096)
    }

    private var imageDisplayScale: CGFloat {
        guard displayScale.isFinite, displayScale > 0 else { return 1 }
        return min(displayScale, 4)
    }

    private var slideContent: some View {
        ZStack(alignment: .bottomLeading) {
            AppSystemColor.elevatedBackground

            if let image {
                // Match the tall app-preview treatment without distorting the
                // artwork. Overflow is cropped inside the bounded page frame.
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: pageWidth, height: pageHeight)
                    .clipped()
            }

            LinearGradient(
                colors: [.clear, .black.opacity(0.78)],
                startPoint: .center,
                endPoint: .bottom
            )

            if !slide.title.isEmpty || !slide.subtitle.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    if !slide.title.isEmpty {
                        Text(slide.title)
                            .font(.headline)
                            .foregroundStyle(.white)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if !slide.subtitle.isEmpty {
                        Text(slide.subtitle)
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.88))
                            .lineLimit(2)
                    }
                }
                .padding(.horizontal, HomeHeroConfiguration.titleHorizontalInset)
                .padding(.bottom, HomeHeroConfiguration.titleBottomInset)
                .frame(
                    maxWidth: .infinity,
                    maxHeight: .infinity,
                    alignment: .bottomLeading
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }

    private var accessibilityLabel: String {
        var label = slide.altText
        if let linkLabel = slide.linkLabel, !linkLabel.isEmpty {
            label += ". \(linkLabel)"
        } else if slide.linkURL != nil {
            label += ". Opens link"
        }
        return label
    }

    @MainActor
    private func loadImage(forWidth width: CGFloat, displayScale: CGFloat) async {
        image = await thumbnailRepository.image(
            for: "homepage-slide-\(slide.id)",
            pointSize: width,
            displayScale: displayScale,
            loadData: { try await apiService.fetchHomepageSlideMediaData(for: slide) }
        )
    }
}
