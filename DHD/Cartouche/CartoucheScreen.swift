import SwiftUI

/// The Cartouche tab: saved addresses, searchable. **Contacts** lists addresses saved to contacts (searchable by name,
/// number or glyph); **Gates** lists saved nearby gates, the Local Cartouche (by name or glyph). Swipe right or
/// long-press to dial, swipe left or long-press to delete.
@MainActor
struct CartoucheScreen: View {
    enum Source: String, CaseIterable, Identifiable {
        case phone = "Contacts"
        case local = "Gates"

        var id: Self { self }
    }

    @State private var model = CartoucheViewModel(storage: .live)
    @State private var localModel = LocalCartoucheViewModel(storage: .live)
    @State private var source = Source.phone
    @State private var deletions = 0
    @State private var query = ""
    let onRedial: (DialingSequence) -> Void

    var body: some View {
        NavigationStack {
            List {
                switch source {
                case .phone:
                    ForEach(results) { entry in
                        CartoucheRow(entry: entry)
                            .savedAddressActions(onDial: { onRedial(entry.dialingSequence) },
                                                 onDelete: { delete { model.delete(entry) } }) {
                                CartoucheRow(entry: entry)
                            }
                    }
                case .local:
                    ForEach(localResults) { entry in
                        LocalCartoucheRow(entry: entry)
                            .savedAddressActions(onDial: { onRedial(entry.dialingSequence) },
                                                 onDelete: { delete { localModel.delete(entry) } }) {
                                LocalCartoucheRow(entry: entry)
                            }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background { StageBackground().ignoresSafeArea() }
            .overlay { emptyState }
            // In the navigation bar, as in the Phone app's Recents, so the list never scrolls under it.
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Picker("Addresses", selection: $source) {
                        ForEach(Source.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 240)
                    .accessibilityIdentifier("cartouche-source")
                }
            }
            .navigationTitle("Cartouche")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, prompt: source == .phone ? "Name, number or glyph" : "Name or glyph")
        }
        .sensoryFeedback(.success, trigger: deletions)
        .onAppear {
            model.load()
            localModel.load()
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        switch source {
        case .phone:
            if model.entries.isEmpty {
                ContentUnavailableView {
                    Label("No Saved Addresses", systemImage: "bookmark")
                } description: {
                    Text("Dial an unknown address on the DHD and save it to a contact to keep it here.")
                }
            } else if results.isEmpty {
                ContentUnavailableView.search(text: query)
            }
        case .local:
            if localModel.entries.isEmpty {
                ContentUnavailableView {
                    Label("No Saved Gates", systemImage: "circle.dashed")
                } description: {
                    Text("Dial a nearby gate on the DHD and save it when the wormhole closes.")
                }
            } else if localResults.isEmpty {
                ContentUnavailableView.search(text: query)
            }
        }
    }

    private var results: Cartouche {
        model.entries(matching: query)
    }

    private var localResults: LocalCartouche {
        localModel.entries(matching: query)
    }

    private func delete(_ action: () -> Void) {
        withAnimation { action() }
        deletions += 1
    }
}

private extension View {
    /// Dial (swipe right) and Delete (swipe left), also in a context menu with `preview`.
    func savedAddressActions<Preview: View>(onDial: @escaping () -> Void, onDelete: @escaping () -> Void,
                                            @ViewBuilder preview: () -> Preview) -> some View {
        let preview = preview()
        return listRowBackground(Rectangle().fill(.ultraThinMaterial))
            .swipeActions(edge: .leading, allowsFullSwipe: false) {
                Button(action: onDial) {
                    Label("Dial", systemImage: "phone.fill")
                }
                .tint(Theme.Colors.chevronAmber)
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button(role: .destructive, action: onDelete) {
                    Label("Delete", systemImage: "trash")
                }
                .tint(.red)
            }
            .contextMenu {
                Button(action: onDial) {
                    Label("Dial", systemImage: "phone.fill")
                }
                Button(role: .destructive, action: onDelete) {
                    Label("Delete", systemImage: "trash")
                }
            } preview: {
                preview
                    .padding()
                    .frame(width: 340)
                    .background(Color(uiColor: .secondarySystemBackground))
            }
    }
}

/// One saved address: who it belongs to, then its seven glyphs as lit chevrons.
private struct CartoucheRow: View {
    let entry: CartoucheEntry

    var body: some View {
        SavedAddressRow(sequence: entry.dialingSequence) {
            Text(entry.name)
                .font(.headline)
                .foregroundStyle(.primary)
            Text(entry.phoneNumber)
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .accessibilityLabel("\(entry.name), \(entry.phoneNumber)")
        .accessibilityIdentifier("cartouche-item-\(entry.id)")
    }
}

/// One saved gate: its name, then its seven glyphs.
private struct LocalCartoucheRow: View {
    let entry: LocalCartoucheEntry

    var body: some View {
        SavedAddressRow(sequence: entry.dialingSequence) {
            Text(entry.name)
                .font(.headline)
                .foregroundStyle(.primary)
        }
        .accessibilityLabel(entry.name)
        .accessibilityIdentifier("local-cartouche-item-\(entry.id)")
    }
}

private struct SavedAddressRow<Title: View>: View {
    let sequence: DialingSequence
    @ViewBuilder let title: Title

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            VStack(alignment: .leading, spacing: 2) {
                title
            }
            ChevronDisplayView(sequence: sequence, tileSize: 38, verticalPadding: 0)
        }
        .padding(.vertical, Theme.Spacing.xs)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityValue(sequence.compactMap { Glyph.named($0)?.name }.joined(separator: ", "))
    }
}

#Preview {
    CartoucheScreen(onRedial: { _ in })
}
