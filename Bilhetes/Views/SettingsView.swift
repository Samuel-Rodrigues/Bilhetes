import SwiftUI

/// What Ajustes can do with the groups (they live in the notes, handled by the manager).
struct GroupActions {
    var all: () -> [String]
    var count: (String) -> Int
    var create: () -> Void
    var rename: (String) -> Void
    var delete: (String) -> Void
}

/// Ajustes, laid out like System Settings: where the group sits, how big the bubbles are,
/// and whether Bilhetes stays above other windows.
struct SettingsView: View {
    @Bindable var settings: BubbleSettings
    let groups: GroupActions

    var body: some View {
        Form {
            Section {
                Picker("Mostrar neste Mac", selection: $settings.visibleGroup) {
                    Text("Todos").tag(String?.none)
                    ForEach(groups.all(), id: \.self) { group in
                        Text(group).tag(String?.some(group))
                    }
                }
                ForEach(groups.all(), id: \.self) { group in
                    HStack {
                        Image(systemName: "folder")
                            .foregroundStyle(.secondary)
                        Text(group)
                        Text(noteCount(group))
                            .foregroundStyle(.tertiary)
                        Spacer()
                        Button("Renomear…") { groups.rename(group) }
                        Button("Apagar…") { groups.delete(group) }
                    }
                    .buttonStyle(.borderless)
                }
                Button("Novo Grupo…", action: groups.create)
                    .buttonStyle(.borderless)
            } header: {
                Text("Grupos")
            } footer: {
                Text("Cada Mac escolhe o grupo que mostra. O grupo de cada nota vai para os seus outros Macs pelo iCloud; notas sem grupo aparecem só em Todos.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section {
                CornerPicker(
                    selected: settings.anchor == nil ? settings.corner : nil,
                    size: settings.size,
                    choose: { settings.corner = $0 }
                )
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
            } header: {
                Text("Posição")
            } footer: {
                Text(settings.anchor == nil
                    ? "Arraste qualquer bolinha ou a barra para mover o grupo; clique num canto para levá-lo até lá."
                    : "O grupo está onde você o soltou. Clique num canto para levá-lo até lá.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker("Estilo", selection: $settings.style) {
                    ForEach(BubbleStyle.allCases) { style in
                        Text(style.title).tag(style)
                    }
                }
                .pickerStyle(.segmented)
                Picker("Tamanho", selection: $settings.size) {
                    ForEach(BubbleSize.allCases) { size in
                        Text(size.title).tag(size)
                    }
                }
                .pickerStyle(.segmented)
            } header: {
                Text("Notas na coluna")
            } footer: {
                Text("Bolinhas mostram a inicial de cada nota; mini cards mostram o título e um resumo.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Atalhos em qualquer app", isOn: $settings.globalShortcuts)
                LabeledContent("Nova nota", value: GlobalHotKeys.newNote.display)
                    .foregroundStyle(settings.globalShortcuts ? .primary : .tertiary)
                LabeledContent("Mostrar ou esconder o Bilhetes", value: GlobalHotKeys.toggleGroup.display)
                    .foregroundStyle(settings.globalShortcuts ? .primary : .tertiary)
            } header: {
                Text("Atalhos")
            } footer: {
                Text("Funcionam mesmo com outro app na frente.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Manter por cima das outras janelas", isOn: $settings.keepOnTop)
            } footer: {
                Text("Bolinhas e cards ficam por cima de tudo, em todas as mesas e sobre apps em tela cheia.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Procurar atualizações automaticamente", isOn: $settings.checkForUpdates)
            } footer: {
                Text("Uma vez por dia o Bilhetes pergunta ao GitHub se há uma versão nova. O pedido leva só a versão do app, nada das suas notas.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 440, height: 700)
    }
}

private extension SettingsView {
    func noteCount(_ group: String) -> String {
        let count = groups.count(group)
        return count == 1 ? "1 nota" : "\(count) notas"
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
