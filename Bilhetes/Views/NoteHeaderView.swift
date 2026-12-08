import SwiftUI

/// Top strip of a note. Dragging it moves the window; the controls appear while the
/// pointer is over the note. A pinned note always shows its pin.
struct NoteHeaderView: View {
    let note: NoteModel
    let actions: NoteActions
    let isHovering: Bool

    @State private var isChoosingColor = false

    private var showsControls: Bool { isHovering || isChoosingColor }

    var body: some View {
        ZStack {
            WindowDragArea()
            HStack(spacing: 2) {
                HeaderButton(
                    systemImage: note.isPinned ? "pin.fill" : "pin",
                    help: note.isPinned ? "Deixar de manter por cima" : "Manter por cima das outras janelas",
                    action: actions.togglePin
                )
                .opacity(showsControls ? 1 : (note.isPinned ? 0.55 : 0))
                .allowsHitTesting(showsControls)

                Spacer(minLength: 0)

                Group {
                    HeaderButton(systemImage: "paintpalette", help: "Cor da nota") {
                        isChoosingColor.toggle()
                    }
                    .popover(isPresented: $isChoosingColor, arrowEdge: .bottom) {
                        ColorChoiceView(selected: note.color) { color in
                            actions.setColor(color)
                            isChoosingColor = false
                        }
                    }
                    HeaderButton(systemImage: "plus", help: "Nova nota", action: actions.newNote)
                    HeaderButton(systemImage: "minus", help: "Fechar (fica a bolinha)", action: actions.collapse)
                    HeaderButton(systemImage: "trash", help: "Mover para a Lixeira", action: actions.delete)
                }
                .opacity(showsControls ? 1 : 0)
                .allowsHitTesting(showsControls)
            }
            .padding(.horizontal, 6)
        }
        .animation(.easeOut(duration: 0.12), value: showsControls)
    }
}

private struct HeaderButton: View {
    let systemImage: String
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 11, weight: .medium))
                .frame(width: 22, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .help(help)
        .accessibilityLabel(help)
    }
}

/// Row of color swatches shown in a popover.
struct ColorChoiceView: View {
    let selected: NoteColor
    let choose: (NoteColor) -> Void

    var body: some View {
        HStack(spacing: 8) {
            ForEach(NoteColor.allCases, id: \.self) { color in
                Button {
                    choose(color)
                } label: {
                    Circle()
                        .fill(Color(nsColor: color.background))
                        .overlay(Circle().strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1))
                        .overlay {
                            if color == selected {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.primary)
                            }
                        }
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .help(color.displayName)
                .accessibilityLabel(color.displayName)
                .accessibilityAddTraits(color == selected ? .isSelected : [])
            }
        }
        .padding(10)
    }
}
