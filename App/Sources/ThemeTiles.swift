import SwiftUI

/// The themes as small tables in their own palettes, in place of a menu (#130).
/// The tiles follow the sheet's color scheme, so they change with Brightness.
struct ThemeTiles: View {
    @Binding var selection: ThemeName
    @ScaledMetric(relativeTo: .caption) private var tileWidth: CGFloat = 64
    @Environment(\.colorScheme) private var scheme
    @Environment(\.theme) private var theme

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: tileWidth), spacing: 12)], spacing: 12) {
            ForEach(ThemeName.allCases, id: \.self) { tile($0) }
        }
        .padding(.vertical, 4)
    }

    private func tile(_ name: ThemeName) -> some View {
        let picked = name == selection
        // The name alone is the button for VoiceOver: an element that spans the drawing has its contrast measured
        // on the picture. So the drawing and the name each take the tap, and the stack around them takes none.
        return VStack(spacing: 0) {
            ZStack {
                RoomBackground()
                TableSurface().padding(6)
                MiniCard(width: tileWidth * 0.22)
            }
            .environment(\.theme, name.palette(for: scheme))
            .frame(height: tileWidth)
            .clipShape(.rect(cornerRadius: 10))
            .overlay {
                if picked { RoundedRectangle(cornerRadius: 10).strokeBorder(theme.formTint, lineWidth: 3) }
            }
            .overlay(alignment: .bottomTrailing) {
                if picked {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(theme.formTint).padding(3)
                }
            }
            .onTapGesture { selection = name }
            .accessibilityHidden(true)
            // The name is the button, at least 44 points high.
            Button { selection = name } label: {
                Text(name.label).font(.caption).frame(maxWidth: .infinity, minHeight: 44).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(picked ? .isSelected : [])
            .accessibilityIdentifier("themeTile")
        }
    }
}

/// A card in the theme's face and ink, as a shape and a symbol: a card face's glyphs are too small to read on a
/// tile, and the audit measures their contrast even when they are hidden.
private struct MiniCard: View {
    let width: CGFloat
    @Environment(\.theme) private var theme

    var body: some View {
        RoundedRectangle(cornerRadius: width * 0.12)
            .fill(theme.cardFace)
            .frame(width: width, height: width * 1.4)
            .overlay { Image(systemName: "suit.spade.fill").font(.system(size: width * 0.55)).foregroundStyle(theme.cardText) }
            .cardShadow(width: width)
    }
}
