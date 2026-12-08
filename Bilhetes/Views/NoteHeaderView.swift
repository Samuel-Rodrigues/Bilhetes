import SwiftUI

/// Top strip of a card (dragging it moves the whole group, like the group bar): a dot in
/// the note's color and when it was last edited (as Notes
/// shows the date above a note); while the pointer is over the card, its controls show in
/// a small floating glass capsule at the right (as macOS 26 toolbars group their buttons).
struct NoteHeaderView: View {
    let note: NoteModel
    let actions: NoteActions
    let isHovering: Bool

    @State private var isChoosingColor = false
    @State private var isFormatting = false

    private var showsControls: Bool { isHovering || isChoosingColor || isFormatting || Self.alwaysShowControls }

    #if DEBUG
    /// `-debugShowCardControls YES` keeps the controls visible, to check their look.
    private static let alwaysShowControls = UserDefaults.standard.bool(forKey: "debugShowCardControls")
    #else
    private static let alwaysShowControls = false
    #endif

    var body: some View {
        ZStack(alignment: .trailing) {
            WindowDragArea(drag: actions.groupDrag)
            HStack(spacing: 6) {
                Circle()
                    .fill(Color(nsColor: note.color.accent))
                    .frame(width: 8, height: 8)
                Text(NoteModel.editedLabel(for: note.updatedAt))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                // Shown only in Todos: in a group view the bar already names it.
                if let group = note.group, actions.visibleGroup() == nil {
                    Text("· \(group)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.leading, 15)
            .allowsHitTesting(false)
            .accessibilityElement(children: .combine)
            HStack(spacing: 0) {
                HeaderButton(help: "Cor da nota") {
                    isChoosingColor.toggle()
                } label: {
                    Image(systemName: "paintpalette.fill")
                        .symbolRenderingMode(.multicolor)
                        .font(.system(size: 12, weight: .medium))
                }
                .popover(isPresented: $isChoosingColor, arrowEdge: .bottom) {
                    ColorChoiceView(selected: note.color) { color in
                        actions.setColor(color)
                        isChoosingColor = false
                    }
                }
                HeaderButton(systemImage: "textformat", help: "Formatar texto") {
                    isFormatting.toggle()
                }
                #if DEBUG
                // `-debugShowFormat YES` opens the format panel at launch, to check it.
                .onAppear {
                    if UserDefaults.standard.bool(forKey: "debugShowFormat") {
                        Task {
                            try? await Task.sleep(for: .seconds(1.5)) // Once the card is on screen.
                            isFormatting = true
                        }
                    }
                }
                #endif
                .popover(isPresented: $isFormatting, arrowEdge: .bottom) {
                    FormatPopover(
                        current: actions.formatState,
                        perform: actions.format,
                        close: { isFormatting = false }
                    )
                }
                GroupMenuButton(note: note, actions: actions)
                HeaderButton(systemImage: "plus", help: "Nova nota", action: actions.newNote)
                HeaderButton(systemImage: "minus", help: "Fechar (fica a bolinha)", action: actions.collapse)
                HeaderButton(systemImage: "trash", help: "Mover para a Lixeira", action: actions.delete)
            }
            .padding(.horizontal, 3)
            .padding(.vertical, 2)
            .glassCapsule()
            .padding(.trailing, 6)
            .opacity(showsControls ? 1 : 0)
            .scaleEffect(showsControls ? 1 : 0.92, anchor: .trailing)
            .allowsHitTesting(showsControls)
        }
        .animation(.spring(duration: 0.25, bounce: 0.15), value: showsControls)
    }
}

/// The folder in the card's controls: which group the note is in, and moving it.
private struct GroupMenuButton: View {
    let note: NoteModel
    let actions: NoteActions
    @State private var isHovered = false

    var body: some View {
        Menu {
            Button {
                actions.moveToGroup(nil)
            } label: {
                checkedLabel("Sem Grupo", checked: note.group == nil)
            }
            let groups = actions.groups()
            if !groups.isEmpty {
                Divider()
                ForEach(groups, id: \.self) { group in
                    Button {
                        actions.moveToGroup(group)
                    } label: {
                        checkedLabel(group, checked: NoteGroups.same(note.group, group))
                    }
                }
            }
            Divider()
            Button("Novo Grupo…", action: actions.moveToNewGroup)
        } label: {
            Image(systemName: note.group == nil ? "folder" : "folder.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .frame(width: 26, height: 22)
        .background(Circle().fill(.primary.opacity(isHovered ? 0.1 : 0)).frame(width: 22, height: 22))
        .onHover { isHovered = $0 }
        .help(note.group.map { "Grupo: \($0)" } ?? "Mover para um grupo")
        .accessibilityLabel("Grupo da nota")
    }

    @ViewBuilder
    private func checkedLabel(_ title: String, checked: Bool) -> some View {
        if checked {
            Label(title, systemImage: "checkmark")
        } else {
            Text(title)
        }
    }
}

private struct HeaderButton<Label: View>: View {
    let help: String
    let action: () -> Void
    @ViewBuilder let label: () -> Label
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            label()
                .frame(width: 26, height: 22)
                .background(Circle().fill(.primary.opacity(isHovered ? 0.1 : 0)).frame(width: 22, height: 22))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(help)
        .accessibilityLabel(help)
    }
}

extension HeaderButton where Label == AnyView {
    init(systemImage: String, help: String, action: @escaping () -> Void) {
        self.help = help
        self.action = action
        self.label = {
            AnyView(
                Image(systemName: systemImage)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
            )
        }
    }
}

private extension View {
    /// Liquid Glass capsule on macOS 26 and later, a material capsule before.
    @ViewBuilder
    func glassCapsule() -> some View {
        if #available(macOS 26.0, *) {
            glassEffect(.regular, in: .capsule)
        } else {
            background(.regularMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(.separator))
        }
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
                        .fill(Color(nsColor: color.accent))
                        .overlay(Circle().strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1))
                        .overlay {
                            if color == selected {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.white)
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
