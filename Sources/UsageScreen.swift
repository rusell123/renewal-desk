import SwiftUI

struct UsageScreen: View {
    @ObservedObject var store: LedgerStore
    let today: Day
    @Binding var month: Day
    @Binding var editor: Editor?
    @State private var pendingDeletion: TokenUsage?

    private var months: [Day] {
        var months = Set(store.tokenUsage.map { $0.day.monthStart })
        months.insert(today.monthStart)
        months.insert(month)
        return months.sorted(by: >)
    }

    var body: some View {
        let report = MonthlyUsage(month: month, entries: store.tokenUsage)
        VStack(spacing: 0) {
            header.modifier(DashboardWidth())
            ScrollView {
                VStack(alignment: .leading, spacing: 23) {
                    HStack(spacing: 12) {
                        totalCard("总用量", count: report.totals.total, tint: Palette.ink)
                        totalCard("输入", count: report.totals.input, tint: Palette.green)
                        totalCard("输出", count: report.totals.output, tint: Category.ai.ink)
                    }
                    if report.records.isEmpty {
                        emptyState
                    } else {
                        serviceTable(report.services)
                        history(report.records)
                    }
                }
                .padding(.bottom, 28)
                .modifier(DashboardWidth())
            }
        }
        .confirmationDialog("删除这条用量记录？", isPresented: deletionPresented, titleVisibility: .visible,
                            presenting: pendingDeletion) { record in
            Button("删除记录", role: .destructive) { store.removeUsage(record.id) }
            Button("取消", role: .cancel) { }
        }
    }

    private var deletionPresented: Binding<Bool> {
        Binding(get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } })
    }

    private var header: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 7) {
                Text("AI API 用量")
                    .font(.system(size: 33, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Picker("统计月份", selection: $month) {
                    ForEach(months, id: \.self) { day in
                        Text(day.monthDisplay).tag(day)
                    }
                }
                .labelsHidden()
                .fixedSize()
            }
            Spacer()
            Button {
                editor = .usage(nil)
            } label: {
                Label("记录用量", systemImage: "plus")
            }
            .buttonStyle(PrimaryButtonStyle())
            .keyboardShortcut("n", modifiers: .command)
        }
        .padding(.top, 27)
        .padding(.bottom, 22)
    }

    private func totalCard(_ title: String, count: Decimal, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Palette.muted)
            Text(count.formatted())
                .font(.system(size: 26, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .monospacedDigit()
                .foregroundStyle(tint)
            Text("tokens")
                .font(.system(size: 11))
                .foregroundStyle(Palette.muted)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Palette.line).allowsHitTesting(false) }
        .accessibilityElement(children: .combine)
    }

    private var emptyState: some View {
        RecordPanel {
            VStack(spacing: 10) {
                Image(systemName: "chart.bar.xaxis")
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(Category.ai.ink)
                    .frame(width: 48, height: 48)
                    .background(Category.ai.tint, in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)
                Text("这个月暂无 API 用量")
                    .font(.system(size: 16, weight: .semibold))
                Text("点击「记录用量」，录入服务名、日期和 token 数。")
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.muted)
                    .multilineTextAlignment(.center)
            }
            .padding(25)
            .frame(maxWidth: .infinity, minHeight: 155)
        }
    }

    private func serviceTable(_ services: [ServiceUsage]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("按服务汇总")
            RecordPanel {
                serviceRow("API 服务", input: "输入", output: "输出", total: "合计", heading: true)
                ForEach(services) { service in
                    divider
                    serviceRow(service.service, input: service.totals.input.formatted(),
                               output: service.totals.output.formatted(), total: service.totals.total.formatted(),
                               heading: false)
                }
            }
        }
    }

    private func serviceRow(_ service: String, input: String, output: String, total: String, heading: Bool) -> some View {
        HStack(spacing: 10) {
            Text(service)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .help(service)
            tokenColumn(input)
            tokenColumn(output)
            tokenColumn(total, emphasis: !heading)
        }
        .foregroundStyle(heading ? Palette.muted : Palette.ink)
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(heading ? "API 服务，输入，输出，合计" : "\(service)，输入 \(input)，输出 \(output)，合计 \(total)")
    }

    private func tokenColumn(_ text: String, emphasis: Bool = false) -> some View {
        Text(text)
            .font(.system(size: 12, weight: emphasis ? .semibold : .medium))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .frame(width: 96, alignment: .trailing)
            .help(text)
    }

    private func history(_ records: [TokenUsage]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("用量记录")
            RecordPanel {
                ForEach(records) { record in
                    if record.id != records.first?.id { divider }
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(record.service)
                                .font(.system(size: 13, weight: .semibold))
                                .lineLimit(1)
                            Text(record.day.display)
                                .font(.system(size: 11))
                                .foregroundStyle(Palette.muted)
                        }
                        Spacer(minLength: 8)
                        Text("\(record.total.formatted()) tokens")
                            .monospacedDigit()
                            .font(.system(size: 12, weight: .medium))
                            .lineLimit(1)
                        Menu {
                            Button("编辑用量") { editor = .usage(record) }
                            Button("删除记录", role: .destructive) { pendingDeletion = record }
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 15, weight: .semibold))
                                .frame(width: 22, height: 24)
                        }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                        .fixedSize()
                        .accessibilityLabel("\(record.service) 用量记录的更多操作")
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .accessibilityElement(children: .contain)
                }
            }
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 19, weight: .semibold))
            .accessibilityAddTraits(.isHeader)
    }

    private var divider: some View {
        Rectangle().fill(Palette.line).frame(height: 1).padding(.horizontal, 14)
    }
}

struct TokenUsageEditor: View {
    let record: TokenUsage?
    @ObservedObject var store: LedgerStore
    let onSaved: (Day) -> Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var serviceFocused: Bool
    @State private var service: String
    @State private var date: Date
    @State private var input: String
    @State private var output: String

    init(record: TokenUsage?, month: Day, store: LedgerStore, onSaved: @escaping (Day) -> Void) {
        self.record = record
        self.store = store
        self.onSaved = onSaved
        let today = Day.today
        _service = State(initialValue: record?.service ?? "")
        _date = State(initialValue: (record?.day ?? (today.monthStart == month ? today : month)).date)
        _input = State(initialValue: record.map { String($0.input) } ?? "")
        _output = State(initialValue: record.map { String($0.output) } ?? "")
    }

    var body: some View {
        let cleanService = service.trimmingCharacters(in: .whitespacesAndNewlines)
        let inputCount = TokenUsage.parseCount(input)
        let outputCount = TokenUsage.parseCount(output)
        let canSave = !cleanService.isEmpty && inputCount != nil && outputCount != nil &&
            ((inputCount ?? 0) > 0 || (outputCount ?? 0) > 0)
        ModalFrame(title: record == nil ? "记录 API 用量" : "编辑 API 用量",
                   confirmTitle: "保存", canSave: canSave, store: store) {
            guard let inputCount, let outputCount else { return }
            let day = Day(date)
            let updated = TokenUsage(id: record?.id ?? UUID(), service: cleanService, day: day,
                                     input: inputCount, output: outputCount)
            if store.saveUsage(updated) {
                onSaved(day)
                dismiss()
            }
        } content: {
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 15) {
                GridRow {
                    Text("API 服务")
                    serviceField
                }
                GridRow {
                    Text("用量日期")
                    LocalDatePicker(label: "用量日期", date: $date, latest: Day.today)
                }
                GridRow {
                    Text("输入 tokens")
                    TextField("0", text: $input)
                        .accessibilityLabel("输入 tokens")
                }
                GridRow {
                    Text("输出 tokens")
                    TextField("0", text: $output)
                        .accessibilityLabel("输出 tokens")
                }
            }
            if inputCount == nil || outputCount == nil {
                Text("请输入非负整数，例如 12500 或 12,500。")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.red)
            }
        }
    }

    private var serviceField: some View {
        let names = Set(store.tokenUsage.map(\.service)).sorted {
            $0.localizedStandardCompare($1) == .orderedAscending
        }
        return HStack(spacing: 7) {
            TextField("例如 OpenAI API", text: $service)
                .accessibilityLabel("API 服务")
                .focused($serviceFocused)
                .onAppear { serviceFocused = true }
            if !names.isEmpty {
                Menu("已有服务") {
                    ForEach(names, id: \.self) { name in
                        Button(name) { service = name }
                    }
                }
                .fixedSize()
            }
        }
    }
}
