import SwiftUI

struct HomeQRScannerButton: View {
    let action: () -> Void
    let reduceTransparency: Bool

    var body: some View {
        Button(action: action) {
            Image(systemName: "qrcode.viewfinder")
                .font(.body)
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .modifier(HomeQRControlSurface(reduceTransparency: reduceTransparency))
        .accessibilityLabel("Scan a QR code")
    }
}
