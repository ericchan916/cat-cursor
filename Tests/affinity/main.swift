import Foundation
import Combine

let dir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let store = dir.appendingPathComponent("regular")
let file = store.appendingPathComponent("affinity.json")
let epoch = Calendar.current.startOfDay(for: Date()).addingTimeInterval(3600)
let cat = "一只三花"
var checks = 0
func verify(_ success: @autoclosure () -> Bool, _ label: String, line: Int = #line) {
    precondition(success(), "第 \(line) 行失败，\(label)")
    checks += 1
}

let a = Affinity(folder: store)
let initial = a.status(for: cat, now: epoch)
verify(initial.total == 0 && initial.today == 0, "初始分数为零")
verify(initial.level == 1 && initial.progress == 0 && initial.goal == 100, "初始等级和门槛")
verify(!FileManager.default.fileExists(atPath: file.path), "无互动时不写入")
var changes = 0
let observer = a.objectWillChange.sink { changes += 1 }
let rules: [(AffinityEvent, Int, Double)] = [(.click,1,60),(.scroll,1,60),(.drag,2,60),(.pet,3,15),(.yarn,2,30)]
verify(rules.count == AffinityEvent.allCases.count, "覆盖全部来源")
for (event, delta, _) in rules {
    verify(a.earn(event, for: cat, now: epoch) == delta, "首次 \(event)")
    verify(a.earn(event, for: cat, now: epoch) == 0, "同帧重复 \(event)")
}
verify(changes == 5 && a.status(for: cat, now: epoch).total == 9, "积分和通知数")
verify(a.status(for: cat, now: epoch).progress == 0.09, "首级进度")
verify(a.earn(.pet, for: "", now: epoch) == 0, "空角色不存档")
verify(a.earn(.pet, for: "小橘", now: epoch) == 3, "独立档案")
a.inherit(from: cat, to: "换装")
a.inherit(from: cat, to: "小橘")
a.inherit(from: "不存在", to: "空白")
a.remove("不存在")
verify(changes == 7 && a.status(for: "小橘", now: epoch).total == 3, "不覆盖其他档案")
verify(a.status(for: "换装", now: epoch) == a.status(for: cat, now: epoch), "换装继承")
verify(a.earn(.pet, for: "换装", now: epoch) == 0, "换装继承冷却")
a.flush()
let after = Affinity(folder: store)
let original = try Data(contentsOf: file)
for (event, _, cooldown) in rules {
    verify(after.earn(event, for: cat, now: epoch.addingTimeInterval(cooldown - 0.05)) == 0, "重启仍在冷却 \(event)")
}
after.flush()
let unchanged = try Data(contentsOf: file)
verify(original == unchanged, "冷却期未改档案")
for (event, points, cooldown) in rules {
    verify(after.earn(event, for: cat, now: epoch.addingTimeInterval(cooldown)) == points, "冷却边界 \(event)")
}
verify(after.status(for: cat, now: epoch).today == 18, "当日累计")
verify(after.status(for: "换装", now: epoch).today == 9, "换装后分开记录")
after.remove("换装")
after.flush()
let restart = Affinity(folder: store)
verify(restart.status(for: "换装", now: epoch) == initial, "已移除")
verify(restart.status(for: cat, now: epoch).total == 18, "旧角色保留")
let midnight = Calendar.current.startOfDay(for: epoch)
let late = midnight.addingTimeInterval(-4)
verify(restart.earn(.pet, for: "夜猫", now: late) == 3, "临近午夜")
verify(restart.status(for: "夜猫", now: midnight).today == 0, "跨日清今日")
verify(restart.status(for: "夜猫", now: midnight).total == 3, "跨日不扣总分")
verify(restart.earn(.pet, for: "夜猫", now: midnight) == 0, "跨日冷却保留")
verify(restart.earn(.yarn, for: "夜猫", now: midnight) == 2, "次日新事件")
verify(restart.status(for: "夜猫", now: midnight).today == 2, "次日累计")
restart.flush()

let levels = dir.appendingPathComponent("levels")
try FileManager.default.createDirectory(at: levels, withIntermediateDirectories: true)
let points: [(Int,Int,Int,Double)] = [(0,1,100,0),(99,1,100,0.99),(100,2,300,0),(200,2,300,0.5),
    (300,3,700,0),(500,3,700,0.5),(700,4,1500,0),(1100,4,1500,0.5),(1500,5,2500,0),
    (2000,5,2500,0.5),(2500,6,3500,0),(9996499,9999,9996500,0.999),(9996500,10000,9996500,1)]
var seed = [String: Any]()
for p in points.map({ $0.0 }) + [Int.max,-1] {
    seed[String(p)] = ["total":p, "today":0, "day":0,"last":[:]] as [String: Any]
}
let seedFile = levels.appendingPathComponent("affinity.json")
try JSONSerialization.data(withJSONObject: seed).write(to: seedFile)
let loaded = Affinity(folder: levels)
for (p,level,goal,progress) in points {
    let s = loaded.status(for: String(p))
    verify(s.total == p && s.level == level && s.goal == goal && abs(s.progress - progress) < 1e-10, "等级 \(p)")
}
verify(loaded.status(for: "-1") == initial && loaded.status(for: String(Int.max)) == initial, "负数及溢出记录隔离")
verify(loaded.earn(.pet, for: "9996499") == 1 && loaded.earn(.scroll, for: "9996499") == 0, "封顶按实际增量")
verify(loaded.earn(.pet, for: "99") == 3 && loaded.status(for: "99").progress == 0.01, "升级保留溢出积分")
loaded.flush()
let bad = dir.appendingPathComponent("bad")
try FileManager.default.createDirectory(at: bad, withIntermediateDirectories: true)
let corrupted = Data("{truncated".utf8)
try corrupted.write(to: bad.appendingPathComponent("affinity.json"))
let repaired = Affinity(folder: bad)
verify(repaired.status(for: cat) == initial, "损坏档案容错")
repaired.earn(.yarn, for: cat)
repaired.flush()
let backup = try FileManager.default.contentsOfDirectory(at: bad, includingPropertiesForKeys: nil)
    .first(where: { $0.lastPathComponent.hasPrefix("affinity-unreadable-") })!
let recovered = try Data(contentsOf: backup)
verify(recovered == corrupted, "损坏档案原样备份")
verify(Affinity(folder: bad).status(for: cat).total == 2, "后续可用")
observer.cancel()
print("亲密度测试通过，共 \(checks) 项")
