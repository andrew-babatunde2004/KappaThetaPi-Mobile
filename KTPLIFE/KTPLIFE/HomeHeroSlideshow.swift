import SwiftUI

struct HomeHeroSlideshow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selectedSlide = 0
    let slides: [HomepageSlide]
    let apiService: KTPAPIService
    let width: CGFloat
    let height: CGFloat
    let topSafeAreaInset: CGFloat
    let reduceTransparency: Bool
    let showsAttendanceScanner: Bool
    let openQRScanner: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            ZStack(alignment: .topLeading) {
                TabView(selection: boundedSelection) {
                    ForEach(slides.enumerated(), id: \.element.id) { index, slide in
                        HomepageSlideView(
                            slide: slide,
                            apiService: apiService,
                            pageWidth: width,
                            pageHeight: height
                        )
                            .frame(width: width, height: height)
                            .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .frame(width: width, height: height)

                if showsAttendanceScanner {
                    HomeQRScannerButton(
                        action: openQRScanner,
                        reduceTransparency: reduceTransparency
                    )
                    .padding(.top, topSafeAreaInset + 10)
                    .padding(.leading, 14)
                }
            }
            .frame(width: width, height: height)
            .contentShape(Rectangle())
            .clipped()

            HomePageControl(
                pageCount: slides.count,
                selectedPage: boundedSelectedSlide,
                reduceTransparency: reduceTransparency
            )
        }
        .frame(width: width)
        .task(id: slides.map(\.id)) {
            await rotateSlidesAutomatically()
        }
        .onChange(of: slides.map(\.id)) { _, _ in
            selectedSlide = min(selectedSlide, max(0, slides.count - 1))
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Chapter highlights slideshow")
    }

    private var boundedSelectedSlide: Int {
        min(max(selectedSlide, 0), max(slides.count - 1, 0))
    }

    private var boundedSelection: Binding<Int> {
        Binding(
            get: { boundedSelectedSlide },
            set: { selectedSlide = min(max($0, 0), max(slides.count - 1, 0)) }
        )
    }

    /// Automatic slideshow rotation is intentionally centralized here. Adjust
    /// `HomeSlideshowConfiguration.rotationInterval` to change the cadence.
    private func rotateSlidesAutomatically() async {
        guard slides.count > 1, !reduceMotion else { return }

        while !Task.isCancelled {
            do {
                try await Task.sleep(for: HomeSlideshowConfiguration.rotationInterval)
            } catch {
                return
            }

            // The server can refresh the slideshow while this task is asleep.
            // Re-check the count before modulo arithmetic to avoid a zero divisor.
            guard slides.count > 1, !reduceMotion else { return }

            let nextSlide = (selectedSlide + 1) % slides.count
            if reduceMotion {
                selectedSlide = nextSlide
            } else {
                withAnimation(.smooth(duration: 0.45)) {
                    selectedSlide = nextSlide
                }
            }
        }
    }
}
