import SwiftUI

struct SubscriptionEditor: View {
    let item: Subscription?
    @ObservedObject var store: LedgerStore
    @Environment(\.dismiss) private var dismiss
    @FocusState private var nameFocused: Bool
    @State private var name: String
    @State private var category: Category
    @State private var due: Date
    @State private var phoneNumber: String
    @State private var note: String
    @State private var renewalRule: String

    init(item: Subscription? = nil, category: Category, store: LedgerStore) {
        self.item = item
        self.store = store
        _name = State(initialValue: item?.name ?? "")
        _category = State(initialValue: category)
        _due = State(initialValue: (item?.due ?? .today).date)
        _phoneNumber = State(initialValue: item?.phoneNumber ?? "")
        _note = State(initialValue: item?.note ?? "")
        _renewalRule = State(initialValue: item?.renewalRule ?? "")
    }

    private var cleanName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        ModalFrame(title: item == nil ? "添加订阅" : "编辑订阅",
                   confirmTitle: "保存", canSave: !cleanName.isEmpty, store: store, save: save) {
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 15) {
                GridRow {
                    Text("服务名称")
                    TextField("例如 旅行 eSIM", text: $name)
                        .focused($nameFocused)
                        .accessibilityLabel("服务名称")
                }
                GridRow {
                    Text("分类")
                    Picker("分类", selection: $category) {
                        ForEach(Category.allCases) { category in
                            Text(category.label).tag(category)
                        }
                    }
                    .labelsHidden()
                }
                GridRow {
                    Text("到期日期")
                    LocalDatePicker(label: "到期日期", date: $due)
                }
                GridRow {
                    Text("手机号码")
                    TextField("选填，可带国际区号", text: $phoneNumber)
                        .accessibilityLabel("手机号码")
                }
                GridRow(alignment: .top) {
                    Text("备注")
                        .padding(.top, 3)
                    VStack(alignment: .leading, spacing: 8) {
                        TextField("选填", text: $note)
                            .accessibilityLabel("备注")
                        Text("续费规则")
                            .font(.system(size: 11))
                            .foregroundStyle(Palette.muted)
                            .accessibilityHidden(true)
                        TextField("选填，例如到期后手动购买新套餐", text: $renewalRule, axis: .vertical)
                            .lineLimit(2...4)
                            .accessibilityLabel("续费规则")
                    }
                }
            }
            .onAppear { nameFocused = true }
        }
    }

    private func save() {
        guard !cleanName.isEmpty else { return }
        var updated = item ?? Subscription(name: cleanName, category: category, due: Day(due))
        updated.name = cleanName
        updated.category = category
        updated.due = Day(due)
        let number = phoneNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.phoneNumber = number.isEmpty ? nil : number
        updated.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let rule = renewalRule.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.renewalRule = rule.isEmpty ? nil : rule
        if store.save(updated) { dismiss() }
    }
}

struct RenewalEditor: View {
    let item: Subscription
    @ObservedObject var store: LedgerStore
    @Environment(\.dismiss) private var dismiss
    @State private var nextDue: Date
    private let base: Day

    init(item: Subscription, store: LedgerStore) {
        self.item = item
        self.store = store
        let base = max(Day.today, item.due)
        self.base = base
        _nextDue = State(initialValue: base.adding(months: 1).date)
    }

    var body: some View {
        let canSave = Day(nextDue) > item.due
        ModalFrame(title: "记录续费", confirmTitle: "更新到期日", canSave: canSave, store: store, save: save) {
            Text(item.name)
                .font(.system(size: 15, weight: .semibold))
                .lineLimit(2)
            if let rule = item.renewalRule, !rule.isEmpty {
                Text("续费规则 · \(rule)")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.muted)
                    .lineLimit(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .help(rule)
            }
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 14) {
                GridRow {
                    Text("当前到期日")
                    Text(item.due.display).foregroundStyle(Palette.muted)
                }
                GridRow {
                    Text("新的到期日")
                    LocalDatePicker(label: "新的到期日", date: $nextDue)
                }
                GridRow {
                    Text("快速选择")
                    HStack(spacing: 5) {
                        ForEach([1, 3, 6, 12], id: \.self) { months in
                            Button("+\(months) 月") {
                                nextDue = base.adding(months: months).date
                            }
                        }
                    }
                }
            }
            Text(canSave ? "从今天或当前到期日（取较晚者）顺延，日期也可手动修改。" : "新的到期日必须晚于当前到期日。")
                .font(.system(size: 12))
                .foregroundStyle(canSave ? Palette.muted : Palette.red)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func save() {
        let due = Day(nextDue)
        guard due > item.due else { return }
        var updated = item
        updated.due = due
        if store.save(updated) { dismiss() }
    }
}

struct SettingsEditor: View {
    @ObservedObject var store: LedgerStore
    @Environment(\.dismiss) private var dismiss
    @State private var days: Int

    init(store: LedgerStore) {
        self.store = store
        _days = State(initialValue: store.ledger.warningDays)
    }

    var body: some View {
        ModalFrame(title: "到期设置", confirmTitle: "保存", canSave: true, store: store) {
            if store.changeWarningDays(days) { dismiss() }
        } content: {
            Stepper(value: $days, in: 0...365) {
                Text(days == 0 ? "到期当天标红" : "提前 \(days) 天标红")
                    .monospacedDigit()
            }
            Text("达到所选天数的订阅以及已过期的订阅会标红。")
                .font(.system(size: 12))
                .foregroundStyle(Palette.muted)
        }
    }
}

struct LocalDatePicker: View {
    let label: String
    @Binding var date: Date
    var latest: Day?

    var body: some View {
        Group {
            if let latest {
                DatePicker(label, selection: $date, in: ...latest.date, displayedComponents: .date)
            } else {
                DatePicker(label, selection: $date, displayedComponents: .date)
            }
        }
        .labelsHidden()
        .environment(\.locale, Locale(identifier: "zh_CN"))
        .environment(\.calendar, Calendar(identifier: .gregorian))
    }
}

struct ModalFrame<Content: View>: View {
    let title: String
    let confirmTitle: String
    let canSave: Bool
    @ObservedObject var store: LedgerStore
    let save: () -> Void
    @ViewBuilder let content: () -> Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            Text(title)
                .font(.system(size: 22, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            content()
            Divider()
            HStack(spacing: 8) {
                Spacer()
                Button("取消") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(confirmTitle, action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSave)
                    .tint(Palette.green)
            }
        }
        .foregroundStyle(Palette.ink)
        .padding(24)
        .frame(width: 420)
        .background(Palette.card)
        .background { SaveErrorAlert(store: store) }
    }
}

struct SaveErrorAlert: View {
    @ObservedObject var store: LedgerStore

    private var presented: Binding<Bool> {
        Binding(get: { store.errorMessage != nil }, set: { if !$0 { store.errorMessage = nil } })
    }

    var body: some View {
        Color.clear
            .alert("续期台数据", isPresented: presented, presenting: store.errorMessage) { _ in
                Button("好", role: .cancel) { }
            } message: { message in
                Text(message)
            }
    }
}
