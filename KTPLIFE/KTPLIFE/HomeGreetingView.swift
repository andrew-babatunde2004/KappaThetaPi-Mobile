import SwiftUI

struct HomeGreetingView: View {
    let todayLabel: String
    let greeting: String
    let showsScanner: Bool
    let openQRScanner: () -> Void

    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Text("KTP LIFE")
                    .font(.headline)
                    .bold()
                    .tracking(2)
                Spacer()
                if showsScanner {
                    Button("Check in", systemImage: "qrcode.viewfinder", action: openQRScanner)
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                        .tint(HomeDesign.accent)
                }
            }
            Text(todayLabel)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(greeting)
                .font(.title2)
                .bold()
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
