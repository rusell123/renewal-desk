import SwiftUI
import AppKit
import Combine

@main
struct RenewalDesk: App {
    @StateObject private var store: LedgerStore

    init() {
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--self-test") {
            do {
                try runSelfTest()
                exit(EXIT_SUCCESS)
            } catch {
                FileHandle.standardError.write(Data("\(error)\n".utf8))
                exit(EXIT_FAILURE)
            }
        }
        if let index = arguments.firstIndex(of: "--data-file"), arguments.indices.contains(index + 1) {
            let file = URL(fileURLWithPath: arguments[index + 1])
            _store = StateObject(wrappedValue: LedgerStore(file: file))
        } else {
            _store = StateObject(wrappedValue: LedgerStore())
        }
    }

    var body: some Scene {
        Window("续期台", id: "subscriptions") {
            Dashboard(store: store)
                .frame(minWidth: 760, minHeight: 540)
        }
        .defaultSize(width: 1000, height: 680)
        .windowToolbarStyle(.unifiedCompact)
    }
}

enum Palette {
    static let paper = Color(red: 0.966, green: 0.963, blue: 0.944)
    static let card = Color(red: 1.0, green: 0.998, blue: 0.979)
    static let ink = Color(red: 0.10, green: 0.16, blue: 0.14)
    static let muted = Color(red: 0.33, green: 0.38, blue: 0.35)
    static let line = Color(red: 0.87, green: 0.88, blue: 0.84)
    static let dark = Color(red: 0.075, green: 0.16, blue: 0.14)
    static let sidebarSelection = Color(red: 0.16, green: 0.25, blue: 0.22)
    static let mint = Color(red: 0.76, green: 0.90, blue: 0.74)
    static let green = Color(red: 0.16, green: 0.37, blue: 0.30)
    static let paleGreen = Color(red: 0.90, green: 0.94, blue: 0.89)
    static let red = Color(red: 0.65, green: 0.19, blue: 0.17)
    static let paleRed = Color(red: 0.98, green: 0.91, blue: 0.87)
    static let sidebarMuted = Color(red: 0.67, green: 0.75, blue: 0.70)
}

extension Category {
    var tint: Color {
        switch self {
        case .esim: Color(red: 0.87, green: 0.93, blue: 0.85)
        case .ai: Color(red: 0.94, green: 0.90, blue: 0.97)
        case .vpn: Color(red: 0.87, green: 0.92, blue: 0.96)
        case .other: Color(red: 0.94, green: 0.91, blue: 0.83)
        }
    }

    var ink: Color {
        switch self {
        case .esim: Palette.green
        case .ai: Color(red: 0.40, green: 0.28, blue: 0.53)
        case .vpn: Color(red: 0.24, green: 0.38, blue: 0.50)
        case .other: Color(red: 0.43, green: 0.34, blue: 0.20)
        }
    }
}

enum Filter: Hashable {
    case connectivity, all, category(Category), soon, overdue, usage, bank

    var title: String {
        switch self {
        case .connectivity: "eSIM 与 VPN"
        case .all: "全部订阅"
        case .category(let category): category.label
        case .soon: "临近到期"
        case .overdue: "已过期"
        case .usage: "AI API 用量"
        case .bank: "银行卡"
        }
    }
}

enum Editor: Identifiable {
    case new(Category), edit(Subscription), renew(Subscription), settings
    case bankCard(BankCard?), transfer
    case usage(TokenUsage?)

    var id: String {
        switch self {
        case .new: "new"
        case .edit(let item): "edit-\(item.id)"
        case .renew(let item): "renew-\(item.id)"
        case .settings: "settings"
        case .bankCard(let card): card?.id.uuidString ?? "add-card"
        case .transfer: "transfer"
        case .usage(let record): record.map { "usage-\($0.id)" } ?? "new-usage"
        }
    }
}

struct Dashboard: View {
    @ObservedObject var store: LedgerStore
    @State private var filter: Filter = .connectivity
    @State private var today = Day.today
    @State private var usageMonth = Day.today.monthStart
    @State private var editor: Editor?
    @State private var pendingDeletion: Subscription?
    @Environment(\.scenePhase) private var scenePhase

    private let clock = Timer.publish(every: 30, on: .main, in: .common).autoconnect()
    private var items: [Subscription] { store.ledger.subscriptions }
    private var connectivityItems: [Subscription] { items.filter { $0.category == .esim || $0.category == .vpn } }
    private var sortedItems: [Subscription] {
        items.sorted {
            if $0.due != $1.due { return $0.due < $1.due }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    private func status(for item: Subscription) -> DueStatus {
        DueStatus(days: item.due.days(from: today), warningDays: store.ledger.warningDays)
    }

    private var visibleItems: [Subscription] {
        sortedItems.filter { item in
            switch filter {
            case .connectivity: item.category == .esim || item.category == .vpn
            case .all: true
            case .category(let category): item.category == category
            case .soon: status(for: item) == .soon
            case .overdue: status(for: item) == .overdue
            case .usage, .bank: false
            }
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Group {
                if filter == .bank {
                    BankScreen(store: store, editor: $editor)
                } else if filter == .usage {
                    UsageScreen(store: store, today: today, month: $usageMonth, editor: $editor)
                } else {
                    VStack(spacing: 0) {
                        header
                        summary
                            .padding(.bottom, 23)
                            .modifier(DashboardWidth())
                        listHeader
                            .padding(.bottom, 12)
                            .modifier(DashboardWidth())
                        ScrollViewReader { proxy in
                            ScrollView {
                                subscriptionList
                                    .id("subscription-list")
                                    .padding(.bottom, 26)
                                    .modifier(DashboardWidth())
                            }
                            .onChange(of: filter) { _ in proxy.scrollTo("subscription-list", anchor: .top) }
                        }
                    }
                }
            }
            .background(Palette.paper)
        }
        .foregroundStyle(Palette.ink)
        .preferredColorScheme(.light)
        .onReceive(clock) { _ in today = .today }
        .onChange(of: scenePhase) { phase in
            if phase == .active { today = .today }
        }
        .sheet(item: $editor) { presentation in
            switch presentation {
            case .new(let category):
                SubscriptionEditor(category: category, store: store)
            case .edit(let item):
                SubscriptionEditor(item: item, category: item.category, store: store)
            case .renew(let item):
                RenewalEditor(item: item, store: store)
            case .settings:
                SettingsEditor(store: store)
            case .bankCard(let card):
                BankCardEditor(card: card, store: store)
            case .transfer:
                CardTransferEditor(store: store)
            case .usage(let record):
                TokenUsageEditor(record: record, month: usageMonth, store: store) { date in
                    usageMonth = date.monthStart
                }
            }
        }
        .confirmationDialog("删除订阅？", isPresented: deletionPresented, titleVisibility: .visible, presenting: pendingDeletion) { item in
            Button("删除「\(item.name)」", role: .destructive) { store.remove(item.id) }
            Button("取消", role: .cancel) { }
        } message: { _ in
            Text("此订阅的到期记录将从续期台移除。")
        }
        .background { if editor == nil { SaveErrorAlert(store: store) } }
    }

    private var deletionPresented: Binding<Bool> {
        Binding(get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } })
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 11) {
                Image(systemName: "calendar.badge.clock")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 38, height: 38)
                    .foregroundStyle(Palette.dark)
                    .background(Palette.mint, in: RoundedRectangle(cornerRadius: 11))
                    .accessibilityHidden(true)
                Text("续期台")
                    .font(.system(size: 21, weight: .bold))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 24)

            VStack(spacing: 4) {
                navigationButton(.connectivity, icon: "antenna.radiowaves.left.and.right", count: connectivityItems.count)
                ForEach([Category.esim, .vpn]) { category in
                    navigationButton(.category(category), icon: category.symbol,
                                     count: items.filter { $0.category == category }.count)
                }
                sidebarDivider
                navigationButton(.all, icon: "rectangle.grid.1x2", count: items.count)
                ForEach([Category.ai, .other]) { category in
                    navigationButton(.category(category), icon: category.symbol,
                                     count: items.filter { $0.category == category }.count)
                }
                sidebarDivider
                navigationButton(.usage, icon: "chart.bar.xaxis", count: nil)
                navigationButton(.bank, icon: "creditcard", count: store.ledger.bank.cards.count)
            }
            .padding(.horizontal, 12)

            Spacer()
            Button {
                editor = .settings
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 15, weight: .medium))
                        .frame(width: 20)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("到期设置")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                        let days = store.ledger.warningDays
                        Text(days == 0 ? "到期当天标红" : "提前 \(days) 天标红")
                            .font(.system(size: 11))
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .accessibilityHidden(true)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(Palette.sidebarMuted)
            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
            .padding(12)
        }
        .frame(width: 182)
        .frame(maxHeight: .infinity)
        .background(Palette.dark)
    }

    private var sidebarDivider: some View {
        Rectangle()
            .fill(.white.opacity(0.13))
            .frame(height: 1)
            .padding(.vertical, 6)
            .padding(.horizontal, 8)
            .accessibilityHidden(true)
    }

    private func navigationButton(_ target: Filter, icon: String, count: Int?) -> some View {
        Button {
            filter = target
        } label: {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 20)
                    .accessibilityHidden(true)
                Text(target.title)
                    .font(.system(size: 13, weight: filter == target ? .semibold : .medium))
                    .fixedSize(horizontal: true, vertical: false)
                Spacer()
                if let count {
                    Text("\(count)")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(filter == target ? Palette.mint : Palette.sidebarMuted)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 36)
            .contentShape(Rectangle())
            .foregroundStyle(filter == target ? Palette.mint : .white.opacity(0.88))
            .background(filter == target ? Palette.sidebarSelection : .clear,
                        in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(filter == target ? .isSelected : [])
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 7) {
                Text(filter == .connectivity ? "eSIM 与 VPN" : "订阅总览")
                    .font(.system(size: 33, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Label(today.display, systemImage: "calendar")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Palette.muted)
                    .monospacedDigit()
            }
            Spacer()
            Button(action: addSubscription) {
                Label("添加订阅", systemImage: "plus")
            }
            .buttonStyle(PrimaryButtonStyle())
            .keyboardShortcut("n", modifiers: .command)
        }
        .padding(.top, 27)
        .padding(.bottom, 22)
        .modifier(DashboardWidth())
    }

    private var summary: some View {
        HStack(spacing: 12) {
            if filter == .connectivity {
                renewalCard(.esim)
                renewalCard(.vpn)
            } else {
                summaryCard(.all, label: "订阅总数", count: items.count, icon: "square.stack", tint: Palette.green)
                summaryCard(.soon, label: "临近到期", count: items.filter { status(for: $0) == .soon }.count,
                            icon: "clock", tint: Palette.red)
                summaryCard(.overdue, label: "已过期", count: items.filter { status(for: $0) == .overdue }.count,
                            icon: "exclamationmark.circle", tint: Palette.red)
            }
        }
    }

    private func renewalCard(_ category: Category) -> some View {
        let entries = sortedItems.filter { $0.category == category }
        let first = entries.first
        let flagged = entries.filter { status(for: $0) != .active }.count
        return Button {
            if first == nil {
                editor = .new(category)
            } else {
                filter = .category(category)
            }
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: category.symbol)
                        .font(.system(size: 15, weight: .semibold))
                        .frame(width: 30, height: 30)
                        .foregroundStyle(category.ink)
                        .background(category.tint, in: RoundedRectangle(cornerRadius: 8))
                        .accessibilityHidden(true)
                    Text(category.label).font(.system(size: 14, weight: .semibold))
                    Spacer()
                    if flagged > 0 {
                        Text("\(flagged) 项待续费")
                            .foregroundStyle(Palette.red)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Palette.paleRed, in: Capsule())
                            .font(.system(size: 11, weight: .medium))
                    }
                    Image(systemName: first == nil ? "plus" : "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Palette.muted)
                        .accessibilityHidden(true)
                }
                if let first {
                    Text(status(for: first).description(days: first.due.days(from: today)))
                        .font(.system(size: 25, weight: .bold))
                        .foregroundStyle(status(for: first) == .active ? Palette.ink : Palette.red)
                        .monospacedDigit()
                    Text("\(first.name) · \(first.due.display)")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.muted)
                        .truncationMode(.middle)
                        .lineLimit(1)
                } else {
                    Text("添加 \(category.label)")
                        .font(.system(size: 25, weight: .semibold))
                        .foregroundStyle(Palette.green)
                    Text("暂无订阅")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.muted)
                }
            }
            .padding(15)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Palette.line).allowsHitTesting(false) }
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }

    private func summaryCard(_ target: Filter, label: String, count: Int, icon: String, tint: Color) -> some View {
        Button {
            filter = filter == target ? .all : target
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 7) {
                    Image(systemName: icon)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(count > 0 ? tint : Palette.muted)
                        .accessibilityHidden(true)
                    Text(label)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Palette.muted)
                }
                Text("\(count)")
                    .font(.system(size: 34, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(count > 0 ? tint : Palette.ink)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(target != .all && filter == target ? tint : Palette.line)
            }
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(label)，\(count) 项")
        .accessibilityAddTraits(filter == target ? .isSelected : [])
    }

    private var listHeader: some View {
        HStack {
            Text(filter == .connectivity ? "到期列表" : filter.title)
                .font(.system(size: 19, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if !visibleItems.isEmpty {
                Text("按到期时间排序")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.muted)
            }
        }
    }

    private var subscriptionList: some View {
        let subscriptions = visibleItems
        return Group {
            if subscriptions.isEmpty {
                emptyList
            } else {
                VStack(spacing: 0) {
                    ForEach(subscriptions) { item in
                        if item.id != subscriptions.first?.id {
                            Rectangle()
                                .fill(Palette.line)
                                .frame(height: 1)
                                .padding(.horizontal, 15)
                        }
                        subscriptionRow(item)
                    }
                }
                .background(Palette.card, in: RoundedRectangle(cornerRadius: 12))
                .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Palette.line).allowsHitTesting(false) }
            }
        }
    }

    private var emptyList: some View {
        VStack(spacing: 11) {
            Image(systemName: "calendar")
                .font(.system(size: 23, weight: .medium))
                .foregroundStyle(Palette.green)
                .frame(width: 52, height: 52)
                .background(Palette.paleGreen, in: RoundedRectangle(cornerRadius: 15))
                .accessibilityHidden(true)
            Text(emptyTitle)
                .font(.system(size: 17, weight: .semibold))
            if filter == .connectivity || items.isEmpty {
                Text(filter == .connectivity ? "添加 eSIM 或 VPN 后，这里会显示到期日和剩余天数。" :
                        "添加订阅后，这里会显示到期日和剩余天数。")
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.muted)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, minHeight: 183)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Palette.line) }
    }

    private var emptyTitle: String {
        switch filter {
        case .connectivity, .all, .category, .usage, .bank: "暂无订阅"
        case .soon: "暂无临近到期的订阅"
        case .overdue: "暂无已过期的订阅"
        }
    }

    private func subscriptionRow(_ item: Subscription) -> some View {
        let days = item.due.days(from: today)
        let status = status(for: item)
        let flagged = status != .active
        return HStack(spacing: 12) {
            Image(systemName: item.category.symbol)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(item.category.ink)
                .frame(width: 39, height: 39)
                .background(item.category.tint, in: RoundedRectangle(cornerRadius: 11))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.name)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(flagged ? Palette.red : Palette.ink)
                    .lineLimit(1)
                HStack(spacing: 5) {
                    Text(item.category.label)
                        .fixedSize(horizontal: true, vertical: false)
                    if let number = item.phoneNumber, !number.isEmpty {
                        Text("·").accessibilityHidden(true)
                        Text(number)
                            .monospacedDigit()
                            .lineLimit(1)
                            .layoutPriority(1)
                            .help(number)
                            .accessibilityLabel("手机号码 \(number)")
                    }
                    if !item.note.isEmpty {
                        Text("·").accessibilityHidden(true)
                        Text(item.note)
                            .lineLimit(1)
                            .help(item.note)
                    }
                }
                .font(.system(size: 11))
                .foregroundStyle(Palette.muted)
                if let rule = item.renewalRule, !rule.isEmpty {
                    Text("续费规则 · \(rule)")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.muted)
                        .lineLimit(1)
                        .help(rule)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 4) {
                Text(status.description(days: days))
                    .font(.system(size: 12, weight: .semibold))
                    .monospacedDigit()
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .foregroundStyle(flagged ? Palette.red : Palette.green)
                    .background(flagged ? Palette.paleRed : Palette.paleGreen, in: Capsule())
                    .accessibilityLabel("\(status.title)，\(status.description(days: days))")
                Text(item.due.display)
                    .font(.system(size: 11))
                    .monospacedDigit()
                    .foregroundStyle(flagged ? Palette.red : Palette.muted)
                    .accessibilityLabel("到期日 \(item.due.display)")
            }
            .fixedSize(horizontal: true, vertical: false)

            Button {
                editor = .renew(item)
            } label: {
                Text("记录续费").font(.system(size: 12, weight: .medium))
            }
            .accessibilityLabel("记录续费 \(item.name)")
            .help("更新到期日")

            Menu {
                Button("编辑订阅") { editor = .edit(item) }
                Button("删除订阅", role: .destructive) { pendingDeletion = item }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 22, height: 24)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("\(item.name) 的更多操作")
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 11)
        .accessibilityElement(children: .contain)
    }

    private func addSubscription() {
        if case .category(let category) = filter {
            editor = .new(category)
        } else {
            editor = .new(.esim)
        }
    }
}

struct DashboardWidth: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 32)
            .frame(maxWidth: 1040)
            .frame(maxWidth: .infinity)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .padding(.horizontal, 14)
            .frame(height: 36)
            .foregroundStyle(.white)
            .background(configuration.isPressed ? Palette.dark : Palette.green,
                        in: RoundedRectangle(cornerRadius: 8))
            .opacity(isEnabled ? 1 : 0.45)
    }
}
