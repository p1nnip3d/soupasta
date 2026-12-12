import SwiftUI

/// Ingredients sent from recipes on the iPhone, ticked off in the shop.
struct ShoppingView: View {
    @Environment(WatchStore.self) private var store

    var body: some View {
        List {
            if store.shopping.isEmpty {
                Text("Открой рецепт на iPhone и нажми «На часы» рядом с ингредиентами.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            ForEach(groups, id: \.title) { group in
                Section(group.title) {
                    ForEach(group.items) { item in
                        Button { store.toggle(item) } label: {
                            HStack(spacing: 8) {
                                Image(systemName: item.taken ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(item.taken ? WatchPalette.primary : .secondary)
                                    .font(.title3)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.name).strikethrough(item.taken)
                                    Text(item.amount).font(.caption2).foregroundStyle(.secondary)
                                }
                                .opacity(item.taken ? 0.55 : 1)
                            }
                        }
                        .accessibilityAddTraits(item.taken ? .isSelected : [])
                    }
                }
            }
            if store.shopping.contains(where: \.taken) {
                Button("Убрать взятое", role: .destructive) { store.clearTaken() }
            }
            if !store.shopping.isEmpty {
                Button("Очистить список", role: .destructive) { store.clearAll() }
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Покупки")
    }

    private var groups: [(title: String, items: [WatchShoppingItem])] {
        var order: [String] = []
        var items: [String: [WatchShoppingItem]] = [:]
        for item in store.shopping {
            if items[item.source] == nil { order.append(item.source) }
            items[item.source, default: []].append(item)
        }
        return order.map { ($0, items[$0] ?? []) }
    }
}
