import SwiftUI

/// A change asked from the format panel (the "Aa" button on a card).
enum FormatCommand {
    case bold, italic, underline, bulletList, checklist
    case color(TextColor?)
    case font(TextFont?)
    case size(TextSize?)
}

/// What the panel shows as on: the formatting where the text is selected.
struct FormatState {
    var style = RunStyle()
    var kind: ParagraphKind = .text
}

/// The "Aa" panel, like the format panel of Notes: bold, italic, underline, lists, text
/// color and font for the selected text (or what is typed next).
struct FormatPopover: View {
    let current: () -> FormatState
    /// Applies the command; returns `true` when the panel should close (nothing was
    /// selected: the change is for what is typed next, so the text gets the focus back).
    let perform: (FormatCommand) -> Bool
    let close: () -> Void

    @State private var state = FormatState()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                toggle("bold", help: "Negrito (⌘B)", on: state.style.bold) { run(.bold) }
                toggle("italic", help: "Itálico (⌘I)", on: state.style.italic) { run(.italic) }
                toggle("underline", help: "Sublinhado (⌘U)", on: state.style.underline) { run(.underline) }
                Divider().frame(height: 22)
                toggle("list.bullet", help: "Lista com marcadores (⇧⌘7)", on: state.kind == .bullet) { run(.bulletList) }
                toggle("checklist", help: "Checklist (⇧⌘L)", on: state.kind.isChecklist) { run(.checklist) }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Cor")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    swatch(nil)
                    ForEach(TextColor.allCases, id: \.self) { swatch($0) }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Tamanho")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    ForEach(Array(TextSize.steps.enumerated()), id: \.offset) { index, size in
                        sizeButton(size, glyph: [11, 13, 16, 20][index])
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Fonte")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    fontButton(nil)
                    ForEach(TextFont.allCases, id: \.self) { fontButton($0) }
                }
            }
        }
        .padding(14)
        .onAppear { state = current() }
    }

    private func run(_ command: FormatCommand) {
        if perform(command) {
            close()
        } else {
            state = current()
        }
    }

    private func toggle(_ symbol: String, help: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 30, height: 26)
                .foregroundStyle(on ? Color.accentColor : .primary)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(on ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.06))
                )
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func swatch(_ color: TextColor?) -> some View {
        let selected = state.style.color == color
        return Button {
            run(.color(color))
        } label: {
            Circle()
                .fill(color.map { Color(nsColor: $0.color) } ?? Color.primary)
                .frame(width: 18, height: 18)
                .overlay {
                    if color == nil {
                        Text("A")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.background)
                    }
                }
                .padding(2)
                .overlay(Circle().strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .help(color?.title ?? "Automática")
        .accessibilityLabel(color?.title ?? "Cor automática")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func sizeButton(_ size: TextSize?, glyph: CGFloat) -> some View {
        let selected = state.style.size == size
        return Button {
            run(.size(size))
        } label: {
            Text("A")
                .font(.system(size: glyph, weight: .semibold))
                .frame(width: 45, height: 30)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(selected ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.06))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 1.5)
                )
        }
        .buttonStyle(.plain)
        .help(size?.title ?? "Normal")
        .accessibilityLabel("Tamanho \(size?.title ?? "normal")")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func fontButton(_ font: TextFont?) -> some View {
        let selected = state.style.font == font
        return Button {
            run(.font(font))
        } label: {
            Text("Aa")
                .font(Font(TextStyle.font(bold: false, italic: false, family: font).withSize(15)))
                .frame(width: 36, height: 30)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(selected ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.06))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 1.5)
                )
        }
        .buttonStyle(.plain)
        .help(font?.title ?? "Sistema")
        .accessibilityLabel(font?.title ?? "Fonte do sistema")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
