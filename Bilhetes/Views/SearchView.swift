import SwiftUI

/// Spotlight-style search over the notes: type, move with ↑ ↓, open with Return, close
/// with Esc. An empty search lists every note, most recently edited first.
struct SearchView: View {
    let store: NoteStore
    let open: (UUID) -> Void
    let close: () -> Void

    @State private var query = ""
    @State private var selection: UUID?
    @FocusState private var isFieldFocused: Bool

    private var results: [NoteSearch.Result] {
        NoteSearch.results(for: query, in: store.notes.map {
            NoteSearch.Candidate(id: $0.id, title: $0.title, text: $0.text, updatedAt: $0.updatedAt)
        })
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.secondary)
                TextField("Buscar notas", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 20))
                    .focused($isFieldFocused)
                    .onSubmit(openSelection)
            }
            .padding(.horizontal, 16)
            .frame(height: 54)

            Divider()

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(results) { result in
                            row(result)
                                .id(result.id)
                                .onTapGesture { open(result.id) }
                        }
                    }
                    .padding(8)
                }
                .overlay {
                    if results.isEmpty {
                        Text(query.isEmpty ? "Nenhuma nota" : "Nenhuma nota com “\(query)”")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                    }
                }
                .onChange(of: selection) { _, id in
                    if let id { proxy.scrollTo(id) }
                }
            }
        }
        .frame(width: 600, height: 400)
        .searchBackground()
        .onAppear {
            isFieldFocused = true
            selection = results.first?.id
        }
        .onChange(of: query) {
            selection = results.first?.id
        }
        .onKeyPress(.downArrow) {
            moveSelection(by: 1)
            return .handled
        }
        .onKeyPress(.upArrow) {
            moveSelection(by: -1)
            return .handled
        }
        .onKeyPress(.escape) {
            close()
            return .handled
        }
    }

    private func row(_ result: NoteSearch.Result) -> some View {
        let note = store.note(id: result.id)
        let isSelected = result.id == selection
        return HStack(alignment: .center, spacing: 10) {
            Circle()
                .fill(Color(nsColor: note?.color.accent ?? .systemGray))
                .frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(result.title)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                if !result.snippet.isEmpty {
                    Text(result.snippet)
                        .font(.system(size: 12))
                        .foregroundStyle(isSelected ? AnyShapeStyle(.white.opacity(0.85)) : AnyShapeStyle(.secondary))
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            if let group = note?.group {
                Label(group, systemImage: "folder")
                    .font(.system(size: 11))
                    .labelStyle(.titleAndIcon)
                    .foregroundStyle(isSelected ? AnyShapeStyle(.white.opacity(0.85)) : AnyShapeStyle(.secondary))
                    .lineLimit(1)
            }
            if let note {
                Text(NoteModel.editedLabel(for: note.updatedAt))
                    .font(.system(size: 11))
                    .foregroundStyle(isSelected ? AnyShapeStyle(.white.opacity(0.8)) : AnyShapeStyle(.tertiary))
            }
        }
        .foregroundStyle(isSelected ? .white : .primary)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSelected ? Color.accentColor : .clear)
        )
        .contentShape(Rectangle())
        .onHover { inside in
            if inside { selection = result.id }
        }
    }

    private func moveSelection(by step: Int) {
        let ids = results.map(\.id)
        guard !ids.isEmpty else { return }
        let current = selection.flatMap { ids.firstIndex(of: $0) } ?? -1
        selection = ids[min(max(current + step, 0), ids.count - 1)]
    }

    private func openSelection() {
        if let selection {
            open(selection)
        }
    }
}

private extension View {
    /// Liquid Glass on macOS 26 and later, a material before; rounded like Spotlight.
    @ViewBuilder
    func searchBackground() -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        if #available(macOS 26.0, *) {
            glassEffect(.regular, in: shape)
        } else {
            background(.regularMaterial, in: shape)
                .overlay(shape.strokeBorder(.separator))
        }
    }
}
