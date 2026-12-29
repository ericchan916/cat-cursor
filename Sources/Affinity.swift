import Foundation
import Combine

enum AffinityEvent: String, Codable, CaseIterable {
    case click, scroll, drag, pet, yarn

    var reward: (points: Int, cooldown: TimeInterval) {
        switch self {
        case .click, .scroll: return (1, 60)
        case .drag: return (2, 60)
        case .pet: return (3, 15)
        case .yarn: return (2, 30)
        }
    }
}

struct AffinityStatus: Equatable {
    let total, level, goal: Int
    let progress: Double
    let today: Int

    private static let milestones = [0, 100, 300, 700, 1500]
    private static let step = 1000
    fileprivate static let ceiling = 1500 + (10_000 - 5) * step

    fileprivate init(total: Int, today: Int) {
        self.total = total
        self.today = today
        let base: Int
        if let next = Self.milestones.firstIndex(where: { $0 > total }) {
            level = next
            base = Self.milestones[next - 1]
            goal = Self.milestones[next]
        } else {
            let extra = (total - 1500) / Self.step
            level = 5 + extra
            base = 1500 + extra * Self.step
            goal = min(base + Self.step, Self.ceiling)
        }
        progress = goal == base ? 1 : Double(total - base) / Double(goal - base)
    }
}

/// Owned by the app's main thread. Only immutable snapshots go to the disk queue.
final class Affinity: ObservableObject {
    let objectWillChange = ObservableObjectPublisher()

    private struct Record: Codable {
        var total = 0
        var today = 0
        var day = Date.distantPast
        var last: [String: Date] = [:]
        var valid: Bool { (0...AffinityStatus.ceiling).contains(total) && (0...total).contains(today) }
    }

    private let file: URL
    private var records: [String: Record] = [:]
    private static let disk = DispatchQueue(label: "catcursor.affinity", qos: .utility)
    private var dayObserver: AnyCancellable?
    private var writable = true

    init(folder: URL) {
        file = folder.appendingPathComponent("affinity.json")
        Self.disk.sync {
            let fs = FileManager.default
            guard fs.fileExists(atPath: file.path) else { return }
            do {
                let data = try Data(contentsOf: file)
                if let decoded = try? JSONDecoder().decode([String: Record].self, from: data) {
                    records = decoded.filter { $0.value.valid }
                    if records.count == decoded.count { return }
                }
                // Keep the original intact even if we cannot make a recovery copy.
                let backup = folder.appendingPathComponent("affinity-unreadable-\(UUID().uuidString).json")
                try fs.copyItem(at: file, to: backup)
            } catch {
                writable = false
                NSLog("无法读取或备份亲密度存档，本次只在内存中更新。%@" , error.localizedDescription)
            }
        }
        let nc = NotificationCenter.default
        dayObserver = nc.publisher(for: .NSCalendarDayChanged)
            .merge(with: nc.publisher(for: .NSSystemTimeZoneDidChange))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.objectWillChange.send() }
    }

    func status(for id: String, now: Date = Date()) -> AffinityStatus {
        guard let r = records[id] else { return AffinityStatus(total: 0, today: 0) }
        let sameDay = Calendar.current.isDate(r.day, inSameDayAs: now)
        return AffinityStatus(total: r.total, today: sameDay ? r.today : 0)
    }

    @discardableResult
    func earn(_ event: AffinityEvent, for id: String, now: Date = Date()) -> Int {
        guard !id.isEmpty else { return 0 }
        var r = records[id] ?? Record()
        let rule = event.reward
        if let last = r.last[event.rawValue] {
            let elapsed = now.timeIntervalSince(last)
            // A clock correction must not lock a profile out indefinitely.
            if elapsed >= 0 && elapsed < rule.cooldown { return 0 }
        }
        let delta = min(rule.points, AffinityStatus.ceiling - r.total)
        guard delta > 0 else { return 0 }
        if !Calendar.current.isDate(r.day, inSameDayAs: now) { r.today = 0 }
        r.day = now
        r.today += delta
        r.total += delta
        r.last[event.rawValue] = now
        update(id, r)
        return delta
    }

    func inherit(from oldID: String, to newID: String) {
        guard !newID.isEmpty, records[newID] == nil, let source = records[oldID] else { return }
        update(newID, source)
    }

    func remove(_ id: String) {
        guard records[id] != nil else { return }
        update(id, nil)
    }

    private func update(_ id: String, _ record: Record?) {
        objectWillChange.send()
        records[id] = record
        guard writable else { return }
        Self.disk.async { [records, file] in
            do {
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try JSONEncoder().encode(records).write(to: file, options: .atomic)
            } catch {
                NSLog("亲密度存档写入失败。%@", error.localizedDescription)
            }
        }
    }

    /// Wait for outstanding atomic writes, e.g. at application termination.
    func flush() { Self.disk.sync {} }
}
