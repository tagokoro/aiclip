import ClipCore
import SwiftUI

/// 履歴ウィンドウの中身。CLI やフックが書き込んだら AppDelegate が reload() を呼ぶ。
final class HistoryModel: ObservableObject {
    let store: Store
    @Published var items: [ClipItem] = []
    @Published var search = "" { didSet { reload() } }
    @Published var selection: ClipItem.ID?

    init(store: Store) {
        self.store = store
        reload()
    }

    func reload() {
        items = (try? store.items(search: search)) ?? []
        if let selection, !items.contains(where: { $0.id == selection }) { self.selection = nil }
    }

    var selected: ClipItem? { items.first { $0.id == selection } }

    func copy(_ item: ClipItem) {
        copyToPasteboard(item.content)
        try? store.touch(id: item.id)
    }

    func togglePin(_ item: ClipItem) {
        try? store.setPinned(id: item.id, !item.pinned)
        reload()
    }

    func delete(_ item: ClipItem) {
        try? store.delete(id: item.id)
        reload()
    }
}

struct HistoryView: View {
    @ObservedObject var model: HistoryModel

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                TextField("検索（概要・中身）", text: $model.search)
                    .textFieldStyle(.roundedBorder)
                    .padding(10)
                List(model.items, selection: $model.selection) { item in
                    HStack(spacing: 6) {
                        Image(systemName: item.symbolName).foregroundStyle(.secondary).frame(width: 16)
                        VStack(alignment: .leading, spacing: 2) {
                            Text((item.pinned ? "★ " : "") + item.summary).lineLimit(1)
                            Text(verbatim: "\(item.kindLabel) · \(addedAt(item.createdAt))").font(.caption).foregroundStyle(.secondary)
                        }
                        if item.risk == .destructive {
                            Spacer()
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
                        }
                    }
                    .padding(.vertical, 2)
                    .contextMenu {
                        Button("コピー") { model.copy(item) }
                        Button(item.pinned ? "ピン留めを外す" : "ピン留め") { model.togglePin(item) }
                        Divider()
                        Button("削除", role: .destructive) { model.delete(item) }
                    }
                }
                .overlay {
                    if model.items.isEmpty {
                        Text(model.search.isEmpty ? "まだ何も保存されていません" : "該当する項目がありません")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(minWidth: 260, idealWidth: 320)

            Group {
                if let item = model.selected {
                    HistoryDetail(item: item, model: model)
                } else {
                    Text("項目を選ぶと中身が表示されます").foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(minWidth: 380)
        }
        .frame(minWidth: 680, minHeight: 420)
    }
}

struct HistoryDetail: View {
    let item: ClipItem
    @ObservedObject var model: HistoryModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Button { model.copy(item) } label: { Label("コピー", systemImage: "doc.on.doc") }
                    .keyboardShortcut("c", modifiers: [.command, .shift])
                Button { model.togglePin(item) } label: {
                    Label(item.pinned ? "ピン留めを外す" : "ピン留め", systemImage: item.pinned ? "pin.slash" : "pin")
                }
                Spacer()
                Button(role: .destructive) { model.delete(item) } label: { Label("削除", systemImage: "trash") }
            }
            .padding(10)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.metaLine)
                        Text("追加した日時: \(addedAtFull(item.createdAt))")
                    }
                    .font(.caption).foregroundStyle(.secondary)
                    Text(item.summary).font(.title3.weight(.semibold)).textSelection(.enabled)
                    if item.risk == .destructive {
                        Label("データの削除など、取り消せない操作です", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red).font(.callout)
                    }
                    if !item.placeholders.isEmpty {
                        Label("置き換えが必要: \(item.placeholders.joined(separator: String(localized: "、", comment: "並べる時の区切り")))", systemImage: "pencil")
                            .foregroundStyle(.orange).font(.callout)
                    }
                    if !item.prompt.isEmpty {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("このときの質問").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            Text(item.prompt).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                        }
                    }
                    Text(AttributedString(item.attributedContent(font: PickerRow.font(for: item))))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .textBackgroundColor)))
                }
                .padding(16)
            }
        }
    }
}
