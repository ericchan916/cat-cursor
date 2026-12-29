import Foundation

enum Store {
    static let folder = URL(fileURLWithPath:CommandLine.arguments[1], isDirectory:true)
}

let suite = "local.catcursor.care.test.\(UUID().uuidString)"
let prefs = UserDefaults(suiteName:suite)!
defer { prefs.removePersistentDomain(forName:suite) }
var tests = 0
func check(_ value: @autoclosure () -> Bool, _ reason: String, line: Int = #line) {
    precondition(value(), "第 \(line) 行，\(reason)")
    tests += 1
}
func fresh() -> CareSchedule {
    prefs.removePersistentDomain(forName:suite)
    return CareSchedule(defaults:prefs)
}

let all = Set(CareKind.allCases)
let morning = Calendar.current.date(from:DateComponents(year:2026,month:12,day:27,hour:9))!
func tick(_ c:CareSchedule,_ second:Int,from start:Date = morning, active:Bool = true, enabled:Set<CareKind> = all) -> CareKind? {
    c.due(now:start.addingTimeInterval(Double(second)),active:active,enabled:enabled)
}
let focus = fresh()
for t in stride(from:0,through:2820,by:30) {
    check(focus.due(now:morning.addingTimeInterval(Double(t)),active:true,enabled:all,canShow:false) == nil,"持续打字时暂缓")
}
check(tick(focus,2821) == .rest, "打字结束继续原来的计时")
let c = fresh()
var timeline = [Int:CareKind]()
for t in 0...4*3600 {
    if let event = tick(c,t) {
        timeline[t] = event
        check(tick(c,t) == nil,"同一时间只出现一次")
    }
}
check(timeline == [2700:.rest, 3600:.water, 5400:.rest, 7200:.water,8100:.rest,
                   10800:.rest,11520:.water,13500:.rest],"白天时间线和重叠顺延")
check(tick(c,0) == nil, "时钟拨回不立即补发")
for t in stride(from: 60, through: 2700, by: 60) {
    check(tick(c,t) == (t == 2700 ? .rest : nil), "时钟调整后继续工作")
}

let pause = fresh()
for t in stride(from:0, to:2700, by:60) { check(tick(pause,t) == nil, "未到时间") }
check(tick(pause,2700,active:false) == nil, "忙碌时延后")
check(tick(pause,2705) == .rest, "空闲时再提示")
check(tick(pause,3600) == nil,"睡眠唤醒不补发")
for t in stride(from:3660, to:6300, by:60) { check(tick(pause,t) == nil,"重新计时") }
for t in 6300...6600 { check(tick(pause,t,active:false) == nil,"离开时不弹出") }
check(tick(pause,6601) == nil,"离开后重新计时")
for t in stride(from:6661, through:9301, by:60) {
    check(tick(pause,t) == (t == 9301 ? .rest : nil), "离开之后首次提醒")
}
let toggles = fresh()
for t in stride(from:0, through:3600, by:60) {
    check(tick(toggles,t,enabled:[.water]) == (t == 3600 ? .water : nil), "只提醒喝水")
}
for t in stride(from:3660, through:7260, by:60) {
    check(tick(toggles,t,enabled:[]) == nil,"全部关闭")
}
check(tick(toggles,7261) == nil,"打开开关不会立即提醒")

let evening = morning.addingTimeInterval(13 * 3600 + 59 * 60) // 22:59
let night = fresh()
check(tick(night,0,from:evening) == nil,"夜间之前")
check(tick(night,60,from:evening) == .night,"23 点整的晚安")
let reopen = CareSchedule(defaults:prefs)
for t in stride(from:120, through:21600, by:60) {
    check(tick(reopen,t,from:evening) == nil,"同一夜重启、午夜后仍不打扰")
}
check(tick(reopen,86400,from:evening) == nil,"第二天开始新一夜")
check(tick(reopen,86460,from:evening) == .night,"第二次晚安")
let midnight = fresh()
check(tick(midnight,4000,from:evening) == nil,"深夜启动有缓冲")
check(tick(midnight,4060,from:evening) == .night,"过了午夜也能晚安")
let off = fresh()
for t in stride(from:0, through:21600, by:60) {
    check(tick(off,t,from:evening,enabled:[.rest,.water]) == nil,"深夜只提醒休息入睡，关闭则不打扰")
}
let close = fresh()
let start = evening.addingTimeInterval(-45 * 60)
for t in stride(from:0, through:3450, by:30) {
    let expected: CareKind? = t == 2700 ? .rest : t == 3420 ? .night : nil
    check(tick(close,t,from:start) == expected,"晚安同样遵守 12 分钟间隔")
}

let text = fresh()
let languages = ["zh-Hans","ja","en","es","fr"]
var longest = [String:Int]()
for language in languages {
    Lang.use(language)
    check(Lang.now?.id == language,"当前语言匹配")
    let count = language == "zh-Hans" ? 12 : 8
    var unique = Set<String>()
    for kind in CareKind.allCases {
        let preview = (0..<count).map { _ in text.line(kind,preview:true) }
        if language == "zh-Hans", kind == .night {
            check(preview[0] == "喵～主人，这么晚了，要注意早点休息吖。","晚安原句")
        }
        check(text.line(kind,preview:true) == preview[0],"预览独立轮换")
        check(unique.isDisjoint(with:preview),"各类提醒文案不相同")
        unique.formUnion(preview)
        var last = ""
        for pass in 0..<5 {
            var seen = Set<String>()
            for i in 0..<count {
                // Recreating the schedule for every real reminder simulates frequent relaunches.
                let line = CareSchedule(defaults:prefs).line(kind)
                if i == 0 && pass == 0 { check(line == preview.first, "预览不影响首次正式提醒") }
                check(!line.isEmpty && line != last && seen.insert(line).inserted,"不跨轮相邻重复、重启不重置")
                last = line
                longest[language] = max(longest[language] ?? 0,line.count)
            }
            check(seen == Set(preview),"每一轮覆盖全部话术")
        }
    }
}
Lang.use("zh-Hans")
prefs.set([Int.max,-1,1,1],forKey:"care.lines.zh-Hans.rest")
check(!text.line(.rest).isEmpty,"意外的轮换记录不会越界")
print("提醒调度、启停、午夜、重启及五语去重测试通过，共 \(tests) 项")
print("各语言最长句子字符数",longest)
