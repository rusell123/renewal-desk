import SwiftUI

private enum BankDeletion {
    case card(BankCard), transfer(CardTransfer)

    var title: String {
        switch self {
        case .card(let card): "移除「\(card.name)」？"
        case .transfer: "删除这条转账记录？"
        }
    }
}

struct BankScreen: View {
    @ObservedObject var store: LedgerStore
    @Binding var editor: Editor?
    @State private var deletion: BankDeletion?

    private var activity: BankActivity { store.ledger.bank }
    private var deletable: Binding<Bool> {
        Binding(get: { deletion != nil }, set: { if !$0 { deletion = nil } })
    }

    var body: some View {
        VStack(spacing: 0) {
            header
                .modifier(DashboardWidth())
            ScrollView {
                VStack(alignment: .leading, spacing: 25) {
                    cardSection
                    historySection
                }
                .padding(.bottom, 28)
                .modifier(DashboardWidth())
            }
        }
        .confirmationDialog(deletion?.title ?? "", isPresented: deletable, titleVisibility: .visible, presenting: deletion) { entry in
            Button("删除", role: .destructive) {
                switch entry {
                case .card(let card): store.removeCard(card.id)
                case .transfer(let transfer): store.removeTransfer(transfer.id)
                }
            }
            Button("取消", role: .cancel) {}
        } message: { entry in
            if case .card = entry {
                Text("这张卡会从卡片列表移除，以往的转账记录会保留。")
            }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Text("银行卡")
                .font(.system(size: 33, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button {
                editor = .bankCard(nil)
            } label: {
                Label("添加银行卡", systemImage: "plus")
            }
            .keyboardShortcut("n", modifiers: .command)
            Button {
                editor = .transfer
            } label: {
                Label("记录转账", systemImage: "arrow.left.arrow.right")
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(activity.cards.count < 2)
            .help(activity.cards.count < 2 ? "添加两张银行卡后可记录转账" : "记录已经完成的转账")
        }
        .padding(.top, 27)
        .padding(.bottom, 22)
    }

    private var cardSection: some View {
        let lastDates = activity.lastTransferDates
        return VStack(alignment: .leading, spacing: 12) {
            sectionTitle("我的银行卡")
            RecordPanel {
                if activity.cards.isEmpty {
                    emptyState("暂无银行卡", detail: "用昵称区分银行卡，方便查看每张卡的转账记录。", icon: "creditcard")
                } else {
                    ForEach(activity.cards) { card in
                        if card.id != activity.cards.first?.id { rowDivider }
                        cardRow(card, lastTransfer: lastDates[card.id])
                    }
                }
            }
        }
    }

    private var historySection: some View {
        let transfers = activity.transfers.reversed().sorted { $0.day > $1.day }
        let names = Dictionary(uniqueKeysWithValues: activity.cards.map { ($0.id, $0.name) })
        return VStack(alignment: .leading, spacing: 12) {
            sectionTitle("转账记录")
            RecordPanel {
                if transfers.isEmpty {
                    emptyState("暂无转账记录",
                               detail: activity.cards.count < 2 ? "添加两张银行卡后，就可以记录它们之间的转账。" : nil,
                               icon: "arrow.left.arrow.right")
                } else {
                    ForEach(transfers) { transfer in
                        if transfer.id != transfers.first?.id { rowDivider }
                        transferRow(transfer, names: names)
                    }
                }
            }
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 19, weight: .semibold))
            .accessibilityAddTraits(.isHeader)
    }

    private var rowDivider: some View {
        Rectangle()
            .fill(Palette.line)
            .frame(height: 1)
            .padding(.horizontal, 15)
    }

    private func emptyState(_ title: String, detail: String?, icon: String) -> some View {
        VStack(spacing: 9) {
            BankIcon(symbol: icon)
            Text(title).font(.system(size: 15, weight: .semibold))
            if let detail {
                Text(detail)
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.muted)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 124)
    }

    private func cardRow(_ card: BankCard, lastTransfer: Day?) -> some View {
        HStack(spacing: 12) {
            BankIcon(symbol: "creditcard")
            Text(card.name)
                .font(.system(size: 14, weight: .semibold))
                .lineLimit(1)
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 4) {
                if let lastTransfer {
                    Text(lastTransfer.display)
                        .font(.system(size: 13, weight: .medium))
                        .monospacedDigit()
                        .accessibilityLabel("上次转账 \(lastTransfer.display)")
                    Text("上次转账")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.muted)
                        .accessibilityHidden(true)
                } else {
                    Text("尚未记录转账")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.muted)
                }
            }
            .fixedSize(horizontal: true, vertical: false)

            BankRowMenu(label: "\(card.name) 的更多操作") {
                Button("编辑昵称") { editor = .bankCard(card) }
                Button("移除银行卡", role: .destructive) { deletion = .card(card) }
            }
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 11)
        .accessibilityElement(children: .contain)
    }

    private func transferRow(_ transfer: CardTransfer, names: [UUID: String]) -> some View {
        let sender = names[transfer.sender.id] ?? transfer.sender.name
        let recipient = names[transfer.recipient.id] ?? transfer.recipient.name
        return HStack(spacing: 12) {
            BankIcon(symbol: "arrow.right")
            HStack(spacing: 8) {
                Text(sender).lineLimit(1)
                Image(systemName: "arrow.right")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Palette.muted)
                Text(recipient).lineLimit(1)
            }
            .font(.system(size: 13, weight: .medium))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("从\(sender)转入\(recipient)")
            Spacer(minLength: 8)
            Text(transfer.day.display)
                .font(.system(size: 12))
                .monospacedDigit()
                .foregroundStyle(Palette.muted)
                .fixedSize(horizontal: true, vertical: false)
            BankRowMenu(label: "转账记录的更多操作") {
                Button("删除记录", role: .destructive) { deletion = .transfer(transfer) }
            }
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 10)
        .accessibilityElement(children: .contain)
    }
}

struct RecordPanel<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        LazyVStack(spacing: 0, content: content)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Palette.line).allowsHitTesting(false) }
    }
}

private struct BankIcon: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 16, weight: .medium))
            .frame(width: 38, height: 38)
            .foregroundStyle(Palette.green)
            .background(Palette.paleGreen, in: RoundedRectangle(cornerRadius: 10))
            .accessibilityHidden(true)
    }
}

private struct BankRowMenu<Content: View>: View {
    let label: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        Menu(content: content) {
            Image(systemName: "ellipsis")
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 22, height: 24)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel(label)
    }
}

struct BankCardEditor: View {
    let card: BankCard?
    @ObservedObject var store: LedgerStore
    @Environment(\.dismiss) private var dismiss
    @FocusState private var nameFocused: Bool
    @State private var name: String

    init(card: BankCard?, store: LedgerStore) {
        self.card = card
        self.store = store
        _name = State(initialValue: card?.name ?? "")
    }

    var body: some View {
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let available = store.ledger.bank.isNameAvailable(cleaned, excluding: card?.id)
        ModalFrame(title: card == nil ? "添加银行卡" : "编辑银行卡昵称",
                   confirmTitle: "保存", canSave: !cleaned.isEmpty && available, store: store) {
            let updated = BankCard(id: card?.id ?? UUID(), name: cleaned)
            if store.saveCard(updated) { dismiss() }
        } content: {
            HStack(spacing: 15) {
                Text("卡片昵称")
                TextField("例如 工行日用卡", text: $name)
                    .accessibilityLabel("卡片昵称")
                    .focused($nameFocused)
                    .onAppear { nameFocused = true }
            }
            if !available {
                Text("已有同名银行卡，请换一个昵称。")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.red)
            }
        }
    }
}

struct CardTransferEditor: View {
    @ObservedObject var store: LedgerStore
    @Environment(\.dismiss) private var dismiss
    @State private var sender: UUID?
    @State private var recipient: UUID?
    @State private var date = Day.today.date

    private var cards: [BankCard] { store.ledger.bank.cards }

    var body: some View {
        ModalFrame(title: "记录转账", confirmTitle: "保存记录",
                   canSave: sender != nil && recipient != nil && sender != recipient, store: store) {
            if let sender, let recipient, store.recordTransfer(from: sender, to: recipient, on: Day(date)) {
                dismiss()
            }
        } content: {
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 15) {
                GridRow {
                    Text("转出卡")
                    picker("转出卡", selection: $sender)
                }
                GridRow {
                    Text("转入卡")
                    picker("转入卡", selection: $recipient)
                }
                GridRow {
                    Text("转账日期")
                    LocalDatePicker(label: "转账日期", date: $date, latest: Day.today)
                }
            }
            if let sender, let recipient, sender == recipient {
                Text("请选择两张不同的银行卡。")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.red)
            }
        }
    }

    private func picker(_ label: String, selection: Binding<UUID?>) -> some View {
        Picker(label, selection: selection) {
            Text("请选择").tag(nil as UUID?)
            ForEach(cards) { card in
                Text(card.name).tag(Optional(card.id))
            }
        }
        .labelsHidden()
    }
}
