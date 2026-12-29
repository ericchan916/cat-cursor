import Foundation

enum CareKind: String, CaseIterable {
    case water, rest, night
}

/// Call once a second on the main thread. Only reminder times and phrase indices
/// persist. Typing, mouse events, and intervals of use are never recorded on disk.
final class CareSchedule {
    private let defaults: UserDefaults
    private var lastDelivery: Date?
    private var lastNight: Date?
    private var lastSafe: Date?
    private var firstSafe: Date?
    private var waterDue: Date?
    private var restDue: Date?
    private var previews: [String: Int] = [:]
    private let restInterval: TimeInterval = 45 * 60
    private let waterInterval: TimeInterval = 60 * 60
    private let minimumGap: TimeInterval = 12 * 60
    private let away: TimeInterval = 3 * 60

    init(defaults: UserDefaults) {
        self.defaults = defaults
        lastDelivery = defaults.object(forKey: "care.lastDelivery") as? Date
        lastNight = defaults.object(forKey: "care.lastNight") as? Date
    }

    /// A short unsafe interval defers a prompt. A longer break, sleep or clock
    /// change starts fresh, so a backlog cannot fire on wake.
    func due(now: Date, active: Bool, enabled: Set<CareKind>, canShow: Bool = true) -> CareKind? {
        if !enabled.contains(.rest) { restDue = nil }
        if !enabled.contains(.water) { waterDue = nil }
        guard !enabled.isEmpty else { firstSafe = nil; lastSafe = nil; return nil }
        guard active else { return nil }

        if let previous = lastDelivery, previous > now {
            lastDelivery = now
            defaults.set(now, forKey: "care.lastDelivery")
        }
        if let previous = lastSafe, (0..<away).contains(now.timeIntervalSince(previous)) {
            // A short typing or drag operation counts as part of the session.
        } else {
            firstSafe = now
            restDue = nil
            waterDue = nil
        }
        lastSafe = now
        let calendar = Calendar.current
        let hour = calendar.component(.hour, from: now)
        let night = hour >= 23 || hour < 5
        if night {
            restDue = nil
            waterDue = nil
        } else {
            if enabled.contains(.rest), restDue == nil { restDue = now.addingTimeInterval(restInterval) }
            if enabled.contains(.water), waterDue == nil { waterDue = now.addingTimeInterval(waterInterval) }
        }
        // Working without a pause still counts. Only delivery needs a quiet moment.
        guard canShow else { return nil }
        if let previous = lastDelivery, now.timeIntervalSince(previous) < minimumGap { return nil }

        let result: CareKind
        if night {
            guard enabled.contains(.night), let firstSafe, now.timeIntervalSince(firstSafe) >= 60 else { return nil }
            // Anchor the whole night to the evening's calendar day, including DST changes.
            let evening = hour < 5 ? calendar.date(byAdding: .day, value: -1, to: now) ?? now : now
            if let lastNight, calendar.isDate(lastNight, inSameDayAs: evening) { return nil }
            lastNight = evening
            defaults.set(evening, forKey: "care.lastNight")
            result = .night
        } else if let rest = restDue, rest <= now, rest <= (waterDue ?? .distantFuture) {
            restDue = now.addingTimeInterval(restInterval)
            result = .rest
        } else if let water = waterDue, water <= now {
            waterDue = now.addingTimeInterval(waterInterval)
            result = .water
        } else {
            return nil
        }
        lastDelivery = now
        defaults.set(now, forKey: "care.lastDelivery")
        return result
    }

    /// Each language and reminder has its own full cycle. The menu can sample
    /// every line without advancing the real reminders or changing their timers.
    func line(_ kind: CareKind, preview: Bool = false) -> String {
        let language = Lang.now?.id ?? "en"
        let locale = Self.phrases[language] == nil ? "en" : language
        let lines = Self.phrases[locale]![kind]!
        let key = "care.lines.\(locale).\(kind.rawValue)"
        if preview {
            let i = previews[key, default: 0]
            previews[key] = (i + 1) % lines.count
            return lines[i]
        }
        // Store the remaining indices followed by the last one spoken. A changed
        // or corrupt list of indices cannot cause an out-of-bounds access.
        let stored = defaults.array(forKey: key) as? [Int] ?? []
        var order = stored.filter { lines.indices.contains($0) }
        if Set(order).count != order.count { order.removeAll() }
        let previous = order.popLast()
        if order.isEmpty {
            order = Array(lines.indices).shuffled()
            if let previous, order.first == previous, order.count > 1 { order.swapAt(0, 1) }
            if previous == nil, let first = order.firstIndex(of: 0) { order.swapAt(0, first) }
        }
        let next = order.removeFirst()
        defaults.set(order + [next], forKey: key)
        return lines[next]
    }

    private static let phrases: [String: [CareKind: [String]]] = [
        "zh-Hans": [
            .water: [
                "喵～主人，陪我喝口水吧。",
                "我舔完爪爪啦，你的水喝了吗？",
                "咕嘟，咕嘟。换你喝两口啦！",
                "主人，杯子里还有水嘛？",
                "我去喝水，咱俩一起呀。",
                "喵呜，水杯是不是空啦？",
                "先喝口水，键盘归我趴一会儿。",
                "主人，去接杯水吧，我在这儿等你。",
                "喵，别光顾着忙，抿一口水呀。",
                "小猫喝完了，轮到主人啦。",
                "水杯就在手边嘛？来一小口吧。",
                "喵～喝口水再接着忙吖。"
            ],
            .rest: [
                "主人，陪我伸个懒腰吧～",
                "喵，我去看窗外啦，你也看看？",
                "小猫要歇爪了，主人也松松手吧。",
                "我数到三，咱俩一起打个哈欠。",
                "坐了好一会儿啦，起来走两步嘛。",
                "喵呜，靠一靠，肩膀放松点儿。",
                "主人，闭会儿眼吧，我替你看着。",
                "陪我去窗边晒会儿太阳嘛。",
                "我都翻了个身啦，你也动一动呀。",
                "喵～手腕转一转，爪爪松一松。",
                "歇会儿吧，给我留个趴的位置。",
                "主人，站起来伸伸胳膊呀。"
            ],
            .night: [
                "喵～主人，这么晚了，要注意早点休息吖。",
                "主人，我给你留了半个枕头。",
                "喵呜，今天就忙到这儿，好不好？",
                "我的眼皮要合上啦，你也早点睡呀。",
                "嘘，小猫要睡了。主人，晚安～",
                "主人，存好手里的活儿就去睡吧。",
                "我把被窝暖好啦，快来睡觉呀。",
                "哈欠都打了三个啦，咱们睡吧。",
                "喵，屏幕也该熄灯啦。",
                "主人，剩下的明天再忙嘛。",
                "夜深啦，陪小猫一起睡个好觉吧。",
                "我先团成一小团，等你关灯哦。"
            ]
        ],
        "en": [
            .water: [
                "Mew, fancy a sip of water with me?",
                "My bowl’s full. How’s your glass?",
                "I’ve had a drink. Your turn!",
                "Refill time? I’ll guard the keyboard.",
                "Two tiny sips for me. How about you?",
                "Psst, is your water within paw’s reach?",
                "One little water break, please?",
                "I’m off to my water bowl. Join me?"
            ],
            .rest: [
                "Mew, stretch with me?",
                "Let’s look out the window for a bit.",
                "My paws need a rest. How about yours?",
                "Fancy a stroll around the room?",
                "Let your shoulders drop a little.",
                "Rest your eyes. I’ll keep watch.",
                "I’m getting up. Come along?",
                "Time for a big cat stretch!"
            ],
            .night: [
                "Mew, it’s late. Let’s get some sleep.",
                "I saved you half the pillow.",
                "One last save, then bed?",
                "I’m keeping your spot warm.",
                "Three yawns already. Lights out?",
                "Time to curl up. Good night!",
                "Shall we leave the rest for tomorrow?",
                "My eyes are closing. Yours too?"
            ]
        ],
        "ja": [
            .water: [
                "にゃあ、一緒にお水を飲もう？",
                "ぼくは飲んだよ。次はきみの番！",
                "コップのお水、まだあるかにゃ？",
                "お水をくんできてね。ここで待ってるよ。",
                "ひとくち、ごくん。きみもどうぞ。",
                "お水、手の届くところにある？",
                "お水休憩にしようにゃ。",
                "ぼくもお水を飲みに行くよ。"
            ],
            .rest: [
                "にゃ～、一緒にのびをしよう。",
                "ちょっと窓の外を見てみようよ。",
                "手を休めよう。ぼくも肉球を休めるね。",
                "部屋をひとまわりしない？",
                "肩の力をふっと抜いてみて。",
                "目を閉じていいよ。ぼくが見てるから。",
                "そろそろ立ち上がってみようか。",
                "ちょっとひと休みしようにゃ。"
            ],
            .night: [
                "もう遅いにゃ。そろそろ寝よう？",
                "まくら、半分あけておいたよ。",
                "保存したら、お布団に行こうね。",
                "お布団、あっためておいたにゃ。",
                "あくびが三つ。もう寝る時間だよ。",
                "丸くなって、おやすみにゃ。",
                "続きは明日にしようよ。",
                "まぶたが重いよ。きみも眠い？"
            ]
        ],
        "fr": [
            .water: [
                "Miaou, on boit un peu d’eau ?",
                "Ma gamelle est pleine. Et ton verre ?",
                "J’ai bu. À ton tour !",
                "Va remplir ton verre, je garde le clavier.",
                "Une petite gorgée avec moi ?",
                "Ton eau est à portée de patte ?",
                "On fait une pause pour boire ?",
                "Je vais boire un coup. Tu viens ?"
            ],
            .rest: [
                "Miaou, on s’étire ensemble ?",
                "Viens voir ce qui se passe dehors.",
                "Je repose mes pattes. Et toi, tes mains ?",
                "On fait le tour de la pièce ?",
                "Tu peux relâcher un peu les épaules.",
                "Ferme les yeux, je monte la garde.",
                "Je me lève. Tu viens ?",
                "Une petite pause avec moi ?"
            ],
            .night: [
                "Miaou, il est tard. Au lit ?",
                "Je t’ai laissé la moitié de l’oreiller.",
                "On sauvegarde et on va dormir ?",
                "Ta place est bien au chaud.",
                "Trois bâillements déjà. On éteint ?",
                "Je me mets en boule. Bonne nuit !",
                "On finit demain ?",
                "Mes yeux se ferment. Les tiens aussi ?"
            ]
        ],
        "es": [
            .water: [
                "Miau, ¿bebemos un poco de agua?",
                "Mi cuenco está lleno. ¿Y tu vaso?",
                "Yo ya bebí. ¡Te toca!",
                "Ve a llenar el vaso. Yo cuido el teclado.",
                "¿Un sorbito conmigo?",
                "¿Tienes agua a mano?",
                "¿Hacemos una pausa para beber?",
                "Voy a por agua. ¿Me acompañas?"
            ],
            .rest: [
                "Miau, ¿nos estiramos juntos?",
                "Ven a mirar por la ventana.",
                "Descanso las patitas. ¿Y tú las manos?",
                "¿Damos una vuelta por la habitación?",
                "Suelta un poquito los hombros.",
                "Cierra los ojos. Yo vigilo.",
                "Me voy a levantar. ¿Vienes?",
                "¿Un descansito conmigo?"
            ],
            .night: [
                "Miau, ya es tarde. ¿Nos vamos a dormir?",
                "Te guardé media almohada.",
                "¿Guardamos el trabajo y nos vamos a la cama?",
                "Te dejé la cama calentita.",
                "Ya bostecé tres veces. ¿Apagamos la luz?",
                "Me hago una bolita. ¡Buenas noches!",
                "¿Dejamos el resto para mañana?",
                "Se me cierran los ojos. ¿A ti también?"
            ]
        ]
    ]
}
