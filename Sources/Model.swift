import Foundation
import Combine

enum Category: String, CaseIterable, Identifiable, Codable {
    case esim, ai, vpn, other

    var id: Self { self }
    var label: String {
        switch self {
        case .esim: "eSIM"
        case .ai: "AI 订阅"
        case .vpn: "VPN"
        case .other: "其他"
        }
    }
    var symbol: String {
        switch self {
        case .esim: "simcard"
        case .ai: "sparkles"
        case .vpn: "shield.lefthalf.filled"
        case .other: "tray"
        }
    }
}

struct Day: Codable, Comparable, Hashable {
    let year: Int
    let month: Int
    let day: Int

    private static var calendar: Calendar { Calendar(identifier: .gregorian) }

    init(_ date: Date) {
        let components = Self.calendar.dateComponents([.year, .month, .day], from: date)
        year = components.year!
        month = components.month!
        day = components.day!
    }

    static var today: Day { Day(.now) }

    var date: Date {
        Self.calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    var display: String { "\(year)年\(month)月\(day)日" }
    var monthDisplay: String { "\(year)年\(month)月" }
    var monthStart: Day {
        Day(Self.calendar.date(from: DateComponents(year: year, month: month, day: 1, hour: 12))!)
    }

    func days(from start: Day) -> Int {
        Self.calendar.dateComponents([.day], from: start.date, to: date).day!
    }

    func adding(days: Int) -> Day {
        Day(Self.calendar.date(byAdding: .day, value: days, to: date)!)
    }

    func adding(months: Int) -> Day {
        Day(Self.calendar.date(byAdding: .month, value: months, to: date)!)
    }

    static func < (lhs: Day, rhs: Day) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }
}

enum DueStatus {
    case active, soon, overdue

    init(days: Int, warningDays: Int) {
        if days < 0 { self = .overdue }
        else if days <= warningDays { self = .soon }
        else { self = .active }
    }

    var title: String {
        switch self {
        case .active: "正常"
        case .soon: "临近到期"
        case .overdue: "已过期"
        }
    }

    func description(days: Int) -> String {
        if days == 0 { return "今天到期" }
        if days < 0 { return "逾期 \(-days) 天" }
        return "剩余 \(days) 天"
    }
}

struct Subscription: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var category: Category
    var due: Day
    var note = ""
    var renewalRule: String?
    var phoneNumber: String?
}

struct TokenUsage: Identifiable, Codable, Equatable {
    var id = UUID()
    var service: String
    var day: Day
    var input: Int64
    var output: Int64

    var serviceKey: String { service.lowercased() }
    var total: Decimal { Decimal(input) + Decimal(output) }

    static func parseCount(_ value: String) -> Int64? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return 0 }
        let groups = trimmed.replacingOccurrences(of: "，", with: ",").split(separator: ",", omittingEmptySubsequences: false)
        guard groups.allSatisfy({ !$0.isEmpty && $0.utf8.allSatisfy { (48...57).contains($0) } }) else { return nil }
        if groups.count > 1 {
            guard groups[0].count <= 3, groups.dropFirst().allSatisfy({ $0.count == 3 }) else { return nil }
        }
        return Int64(groups.joined())
    }
}

struct TokenTotals: Equatable {
    var input: Decimal = 0
    var output: Decimal = 0
    var total: Decimal { input + output }

    mutating func add(_ usage: TokenUsage) {
        input += Decimal(usage.input)
        output += Decimal(usage.output)
    }
}

struct ServiceUsage: Identifiable {
    let id: String
    let service: String
    var totals = TokenTotals()
}

struct MonthlyUsage {
    let records: [TokenUsage]
    let services: [ServiceUsage]
    let totals: TokenTotals

    init(month: Day, entries: [TokenUsage]) {
        records = entries.reversed()
            .filter { $0.day.year == month.year && $0.day.month == month.month }
            .sorted { $0.day > $1.day }
        var totals = TokenTotals()
        var services: [String: ServiceUsage] = [:]
        for record in records {
            totals.add(record)
            services[record.serviceKey, default: ServiceUsage(id: record.serviceKey, service: record.service)]
                .totals.add(record)
        }
        self.totals = totals
        self.services = services.values.sorted {
            if $0.totals.total != $1.totals.total { return $0.totals.total > $1.totals.total }
            return $0.service.localizedStandardCompare($1.service) == .orderedAscending
        }
    }
}

struct BankCard: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
}

struct CardTransfer: Identifiable, Codable, Equatable {
    var id = UUID()
    var sender: BankCard
    var recipient: BankCard
    var day: Day
}

struct BankActivity: Codable, Equatable {
    var cards: [BankCard] = []
    var transfers: [CardTransfer] = []

    func isNameAvailable(_ name: String, excluding id: UUID?) -> Bool {
        !cards.contains { $0.id != id && $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame }
    }

    var lastTransferDates: [UUID: Day] {
        var dates: [UUID: Day] = [:]
        for transfer in transfers {
            for card in [transfer.sender, transfer.recipient] {
                dates[card.id] = max(dates[card.id] ?? transfer.day, transfer.day)
            }
        }
        return dates
    }
}

struct Ledger: Codable, Equatable {
    var subscriptions: [Subscription] = []
    var warningDays = 7
    var bank = BankActivity()

    private enum CodingKeys: String, CodingKey {
        case subscriptions, warningDays, bank
    }

    init() {}

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        subscriptions = try values.decode([Subscription].self, forKey: .subscriptions)
        warningDays = try values.decode(Int.self, forKey: .warningDays)
        bank = try values.decodeIfPresent(BankActivity.self, forKey: .bank) ?? BankActivity()
    }
}

@MainActor
final class LedgerStore: ObservableObject {
    @Published private(set) var ledger = Ledger()
    @Published private(set) var tokenUsage: [TokenUsage] = []
    @Published var errorMessage: String?
    private let file: URL
    private let usageFile: URL
    private var readingFailed = false
    private var usageReadingFailed = false

    nonisolated static var defaultFile: URL {
        URL.applicationSupportDirectory
            .appendingPathComponent("RenewalDesk", isDirectory: true)
            .appendingPathComponent("subscriptions.json")
    }

    init(file: URL = LedgerStore.defaultFile) {
        self.file = file
        // Older versions rewrite the subscriptions file, so keep token records in their own file.
        usageFile = file.deletingPathExtension().appendingPathExtension("usage.json")
        reload()
        loadUsage()
    }

    private func reload() {
        do {
            ledger = try JSONDecoder().decode(Ledger.self, from: Data(contentsOf: file))
            readingFailed = false
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            ledger = Ledger()
            readingFailed = false
        } catch {
            readingFailed = true
            errorMessage = "无法读取续期台数据。为保留现有文件，应用已暂停保存。\n\(file.path)\n\(error.localizedDescription)"
        }
    }

    private func loadUsage() {
        do {
            tokenUsage = try JSONDecoder().decode([TokenUsage].self, from: Data(contentsOf: usageFile))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            tokenUsage = []
        } catch {
            usageReadingFailed = true
            errorMessage = "无法读取 API 用量。为保留原有文件，已暂停保存用量。\n\(usageFile.path)\n\(error.localizedDescription)"
        }
    }

    @discardableResult
    func save(_ subscription: Subscription) -> Bool {
        var updated = ledger
        if let index = updated.subscriptions.firstIndex(where: { $0.id == subscription.id }) {
            updated.subscriptions[index] = subscription
        } else {
            updated.subscriptions.append(subscription)
        }
        return commit(updated)
    }

    @discardableResult
    func remove(_ id: UUID) -> Bool {
        var updated = ledger
        updated.subscriptions.removeAll { $0.id == id }
        return commit(updated)
    }

    @discardableResult
    func changeWarningDays(_ days: Int) -> Bool {
        var updated = ledger
        updated.warningDays = days
        return commit(updated)
    }

    @discardableResult
    func saveCard(_ card: BankCard) -> Bool {
        let name = card.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, ledger.bank.isNameAvailable(name, excluding: card.id) else { return false }
        var updated = ledger
        let entry = BankCard(id: card.id, name: name)
        if let index = updated.bank.cards.firstIndex(where: { $0.id == card.id }) {
            updated.bank.cards[index] = entry
        } else {
            updated.bank.cards.append(entry)
        }
        return commit(updated)
    }

    @discardableResult
    func recordTransfer(from senderID: UUID, to recipientID: UUID, on day: Day) -> Bool {
        guard senderID != recipientID, day <= .today,
              let sender = ledger.bank.cards.first(where: { $0.id == senderID }),
              let recipient = ledger.bank.cards.first(where: { $0.id == recipientID })
        else { return false }
        var updated = ledger
        updated.bank.transfers.append(CardTransfer(sender: sender, recipient: recipient, day: day))
        return commit(updated)
    }

    @discardableResult
    func removeCard(_ id: UUID) -> Bool {
        var updated = ledger
        updated.bank.cards.removeAll { $0.id == id }
        return commit(updated)
    }

    @discardableResult
    func removeTransfer(_ id: UUID) -> Bool {
        var updated = ledger
        updated.bank.transfers.removeAll { $0.id == id }
        return commit(updated)
    }

    @discardableResult
    func saveUsage(_ usage: TokenUsage) -> Bool {
        var entry = usage
        entry.service = entry.service.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !entry.service.isEmpty, entry.day <= .today, entry.input >= 0, entry.output >= 0,
              entry.input > 0 || entry.output > 0 else { return false }
        var updated = tokenUsage
        if let existing = updated.first(where: { $0.id != entry.id && $0.serviceKey == entry.serviceKey }) {
            entry.service = existing.service
        }
        if let index = updated.firstIndex(where: { $0.id == entry.id }) {
            updated[index] = entry
        } else {
            updated.append(entry)
        }
        return commitUsage(updated)
    }

    @discardableResult
    func removeUsage(_ id: UUID) -> Bool {
        commitUsage(tokenUsage.filter { $0.id != id })
    }

    private func commitUsage(_ updated: [TokenUsage]) -> Bool {
        guard !usageReadingFailed else {
            errorMessage = "无法读取现有 API 用量，请检查文件后重新打开续期台。\n\(usageFile.path)"
            return false
        }
        do {
            try write(updated, to: usageFile)
            tokenUsage = updated
            return true
        } catch {
            errorMessage = "无法保存 API 用量。\n\(error.localizedDescription)"
            return false
        }
    }

    private func commit(_ updated: Ledger) -> Bool {
        guard !readingFailed else {
            errorMessage = "无法读取现有数据，请检查文件后重新打开续期台。\n\(file.path)"
            return false
        }
        do {
            try write(updated, to: file)
            ledger = updated
            return true
        } catch {
            errorMessage = "无法保存续期台数据。\n\(error.localizedDescription)"
            return false
        }
    }

    private func write<Value: Encodable>(_ value: Value, to destination: URL) throws {
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(value).write(to: destination, options: .atomic)
    }
}

@MainActor
func runSelfTest() throws {
    struct Failure: Error, CustomStringConvertible { var description: String }
    func check(_ condition: @autoclosure () -> Bool, _ message: String) throws {
        guard condition() else { throw Failure(description: message) }
    }

    let today = Day.today
    try check(today.days(from: today) == 0, "Due today must be zero")
    try check(today.adding(days: 7).days(from: today) == 7, "Days are measured on the calendar")
    try check(DueStatus(days: -1, warningDays: 7) == .overdue, "Overdue boundary")
    try check(DueStatus(days: 0, warningDays: 7) == .soon, "Due today boundary")
    try check(DueStatus(days: 7, warningDays: 7) == .soon, "Warning window is inclusive")
    try check(DueStatus(days: 8, warningDays: 7) == .active, "Outside warning window")
    try check(DueStatus(days: 1, warningDays: 0) == .active, "Zero-day warning setting")
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .current
    func day(_ year: Int, _ month: Int, _ day: Int) -> Day {
        Day(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!)
    }
    try check(day(2024, 1, 31).adding(months: 1) == day(2024, 2, 29), "Renewal near leap-year month end")
    try check(day(2025, 1, 31).adding(months: 1) == day(2025, 2, 28), "Renewal near month end")
    try check(day(2026, 3, 9).days(from: day(2026, 3, 7)) == 2, "Spring clock change")
    try check(day(2026, 11, 2).days(from: day(2026, 10, 31)) == 2, "Fall clock change")

    let temporary = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: temporary) }
    let file = temporary.appendingPathComponent("subscriptions.json")
    let store = LedgerStore(file: file)
    try check(store.ledger.subscriptions.isEmpty && store.errorMessage == nil, "Empty first launch")
    var item = Subscription(name: "旅行 eSIM", category: .esim, due: today, note: "测试备注")
    try check(store.save(item), "Create subscription")
    try check(LedgerStore(file: file).ledger.subscriptions == [item] && item.renewalRule == nil,
              "Read subscriptions saved without a renewal rule")
    item.renewalRule = "手动购买新套餐\n到期后从首次激活时开始计时"
    try check(store.save(item), "Add a renewal rule to an existing subscription")
    let existing = LedgerStore(file: file)
    try check(existing.ledger.subscriptions == [item] && item.phoneNumber == nil,
              "Read older subscriptions with a rule and no phone number")
    item.phoneNumber = "+1 (202) 555-0147"
    try check(existing.save(item), "Save a phone number on an existing subscription")
    item.due = today.adding(months: 1)
    item.name = "欧洲 eSIM"
    try check(existing.save(item), "Edit and renew by ID")
    try check(existing.changeWarningDays(14), "Change warning threshold")
    let reopened = LedgerStore(file: file)
    try check(reopened.ledger.subscriptions == [item] && reopened.ledger.warningDays == 14, "Persist updates")
    try check(reopened.ledger.subscriptions.first?.renewalRule == item.renewalRule &&
              reopened.ledger.subscriptions.first?.note == "测试备注",
              "Keep a multiline renewal rule and ordinary note through renewal")
    try check(reopened.ledger.subscriptions.first?.phoneNumber == "+1 (202) 555-0147",
              "Keep the original phone number formatting through renewal")
    let olderFile = temporary.appendingPathComponent("older-version.json")
    let legacy: [String: Any] = ["subscriptions": [], "warningDays": 11]
    try JSONSerialization.data(withJSONObject: legacy).write(to: olderFile)
    let legacyStore = LedgerStore(file: olderFile)
    try check(legacyStore.errorMessage == nil && legacyStore.ledger.warningDays == 11 &&
              legacyStore.ledger.bank == BankActivity(), "Read older subscription files")
    let sender = BankCard(name: "工资卡")
    let recipient = BankCard(name: "储蓄卡")
    try check(reopened.saveCard(sender) && reopened.saveCard(recipient), "Save bank cards")
    try check(!reopened.saveCard(BankCard(name: " 工资卡 ")), "Reject duplicate card names")
    try check(!reopened.recordTransfer(from: sender.id, to: sender.id, on: today), "Reject same-card transfer")
    try check(!reopened.recordTransfer(from: sender.id, to: recipient.id, on: today.adding(days: 1)), "Reject future transfer")
    try check(reopened.recordTransfer(from: sender.id, to: recipient.id, on: today), "Record transfer between cards")
    let afterTransfer = LedgerStore(file: file)
    try check(afterTransfer.ledger.subscriptions == [item], "Bank writes preserve subscription data")
    try check(afterTransfer.ledger.bank.cards == [sender, recipient], "Persist bank cards")
    guard let logged = afterTransfer.ledger.bank.transfers.first else {
        throw Failure(description: "Reloaded transfer missing")
    }
    try check(logged.sender == sender && logged.recipient == recipient && logged.day == today, "Persist transfer details")
    try check(afterTransfer.ledger.bank.lastTransferDates == [sender.id: today, recipient.id: today],
              "Show last transfer for both cards")
    try check(afterTransfer.recordTransfer(from: recipient.id, to: sender.id, on: today.adding(days: -15)),
              "Allow recording an earlier transfer")
    try check(afterTransfer.ledger.bank.lastTransferDates == [sender.id: today, recipient.id: today],
              "Earlier entry does not replace last transfer")
    try check(afterTransfer.removeCard(sender.id), "Remove card")
    try check(afterTransfer.ledger.bank.transfers.contains(logged), "Keep history when a card is removed")
    try check(!afterTransfer.recordTransfer(from: sender.id, to: recipient.id, on: today), "Reject missing card")
    try check(afterTransfer.removeTransfer(logged.id), "Remove transfer entry")
    try check(afterTransfer.ledger.bank.lastTransferDates[recipient.id] == today.adding(days: -15),
              "Recalculate last transfer after removing an entry")

    try check(TokenUsage.parseCount("12,500") == 12500 && TokenUsage.parseCount("8，250") == 8250,
              "Accept grouped token counts")
    try check(TokenUsage.parseCount("-1") == nil && TokenUsage.parseCount("2.5") == nil &&
              TokenUsage.parseCount("1,00") == nil && TokenUsage.parseCount("9223372036854775808") == nil,
              "Reject invalid or overflowing token counts")
    var usage = TokenUsage(service: " Example API ", day: today, input: 1000, output: 300)
    try check(afterTransfer.saveUsage(usage), "Record API tokens")
    try check(afterTransfer.saveUsage(TokenUsage(service: "example api", day: today, input: 200, output: 20)),
              "Record additional tokens for an existing service")
    try check(afterTransfer.saveUsage(TokenUsage(service: "Another API", day: today, input: 100, output: 10)),
              "Record another API service")
    let priorMonth = today.monthStart.adding(days: -1)
    try check(afterTransfer.saveUsage(TokenUsage(service: "Example API", day: priorMonth, input: 2020, output: 0)),
              "Record tokens in a prior month")
    try check(!afterTransfer.saveUsage(TokenUsage(service: "Invalid API", day: today, input: -1, output: 1)),
              "Reject negative token counts")
    usage.input = 2000
    try check(afterTransfer.saveUsage(usage), "Edit usage without adding another record")
    let reloadedUsage = LedgerStore(file: file)
    let report = MonthlyUsage(month: today, entries: reloadedUsage.tokenUsage)
    try check(report.records.count == 3 && report.services.map(\.service) == ["Example API", "Another API"] &&
              report.totals == TokenTotals(input: 2300, output: 330) && report.totals.total == 2630,
              "Group services and report the correct monthly totals")
    try check(MonthlyUsage(month: priorMonth, entries: reloadedUsage.tokenUsage).totals.total == 2020,
              "Keep months separate")
    try check(TokenUsage(service: "Very large", day: today, input: .max, output: .max).total ==
              Decimal(Int64.max) * 2, "Avoid overflow when summing tokens")
    try check(reloadedUsage.ledger == afterTransfer.ledger, "Usage writes leave subscriptions and bank records intact")
    try check(reloadedUsage.removeUsage(usage.id), "Remove incorrect usage")
    try check(LedgerStore(file: file).tokenUsage.count == 3, "Persist usage deletion")
    try check(afterTransfer.remove(item.id), "Delete subscription")
    let afterDeletion = LedgerStore(file: file)
    try check(afterDeletion.ledger.subscriptions.isEmpty && afterDeletion.tokenUsage.count == 3,
              "Subscription writes preserve usage records")
    let corrupt = Data("invalid JSON".utf8)
    try corrupt.write(to: file)
    let brokenStore = LedgerStore(file: file)
    try check(!brokenStore.save(item), "Refuse to overwrite unreadable data")
    let preserved = try Data(contentsOf: file)
    try check(preserved == corrupt, "Keep unreadable data intact")
    let blockedURL = file.appendingPathComponent("invalid/subscriptions.json")
    let blockedStore = LedgerStore(file: blockedURL)
    try check(!blockedStore.save(item) && blockedStore.ledger.subscriptions.isEmpty, "Failed save keeps state unchanged")
    print("All renewal, banking history, monthly API usage, and storage checks passed.")
}
