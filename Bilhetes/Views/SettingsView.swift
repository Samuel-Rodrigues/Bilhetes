import SwiftUI

/// Ajustes: where the bubbles of collapsed notes line up, and how big they are.
struct SettingsView: View {
    @Bindable var settings: BubbleSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Bolinhas")
                    .font(.headline)
                Text("As bolinhas de todas as notas ficam juntas, com os cards abertos ao lado. Arraste qualquer bolinha para mover o grupo, ou clique num canto para levá-lo até lá.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            CornerPicker(
                selected: settings.anchor == nil ? settings.corner : nil,
                size: settings.size,
                choose: { settings.corner = $0 }
            )
            .frame(maxWidth: .infinity)
            if settings.anchor != nil {
                Text("Agora o grupo está onde você o soltou.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }

            LabeledContent("Tamanho") {
                Picker("Tamanho", selection: $settings.size) {
                    ForEach(BubbleSize.allCases) { size in
                        Text(size.title).tag(size)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 220)
            }
        }
        .padding(20)
        .frame(width: 360)
    }
}

/// A small drawing of the screen: click a corner to put the bubbles there. No corner is
/// marked while the group sits where it was dragged.
private struct CornerPicker: View {
    let selected: BubbleCorner?
    let size: BubbleSize
    let choose: (BubbleCorner) -> Void

    var body: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(.quaternary)
                .frame(height: 10)
            Grid(horizontalSpacing: 0, verticalSpacing: 0) {
                GridRow {
                    cell(.topLeft)
                    cell(.topRight)
                }
                GridRow {
                    cell(.bottomLeft)
                    cell(.bottomRight)
                }
            }
        }
        .frame(width: 280, height: 175)
        .background(Color(nsColor: .textBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.separator))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Posição das bolinhas na tela")
    }

    private func cell(_ corner: BubbleCorner) -> some View {
        CornerCell(corner: corner, isSelected: corner == selected, dot: dotSize) {
            withAnimation(.easeInOut(duration: 0.2)) { choose(corner) }
        }
    }

    private var dotSize: CGFloat {
        switch size {
        case .small: 11
        case .medium: 13
        case .large: 15
        }
    }
}

private struct CornerCell: View {
    let corner: BubbleCorner
    let isSelected: Bool
    let dot: CGFloat
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            ZStack(alignment: alignment) {
                RoundedRectangle(cornerRadius: 6)
                    .fill(highlight)
                    .padding(4)
                VStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { index in
                        Circle()
                            .fill(dotColor(index))
                            .overlay(Circle().strokeBorder(isSelected ? AnyShapeStyle(.separator) : AnyShapeStyle(.clear)))
                            .frame(width: dot, height: dot)
                    }
                }
                .padding(10)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel(corner.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .help(corner.title)
    }

    private var alignment: Alignment {
        switch corner {
        case .topLeft: .topLeading
        case .topRight: .topTrailing
        case .bottomLeft: .bottomLeading
        case .bottomRight: .bottomTrailing
        }
    }

    private var highlight: Color {
        if isSelected { return Color.accentColor.opacity(0.14) }
        return isHovered ? Color.primary.opacity(0.05) : .clear
    }

    private func dotColor(_ index: Int) -> Color {
        guard isSelected else { return Color.secondary.opacity(isHovered ? 0.45 : 0.22) }
        // The note colors, so the selected corner looks like real bubbles.
        let colors: [NoteColor] = [.yellow, .pink, .green]
        return Color(nsColor: colors[index].background)
    }
}
