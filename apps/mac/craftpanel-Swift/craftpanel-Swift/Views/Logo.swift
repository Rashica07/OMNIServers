import SwiftUI

/// The OMNI cube, the same picture the Windows/Linux app and the website use (`site/assets/icons/mark.svg`).
/// It is the brand, so it stays crimson whatever theme or accent is chosen.
struct LogoMark: View {
    var size: CGFloat = 26
    private static let picture = Bundle.main.url(forResource: "mark", withExtension: "png").flatMap(NSImage.init(contentsOf:))

    var body: some View {
        Group {
            if let picture = Self.picture { Image(nsImage: picture).resizable().interpolation(.high).scaledToFit() }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The cube next to the name.
struct Wordmark: View {
    var size: CGFloat = 26

    var body: some View {
        HStack(spacing: 10) {
            LogoMark(size: size)
            Text("OMNIServers").font(CPFont.display(size * 0.65, weight: .semibold)).foregroundStyle(CPColor.ink)
        }
    }
}
