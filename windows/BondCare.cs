using System;
using System.Collections.Generic;
using System.Linq;

/// Session timers are memory-only. A three-minute pause or sleep cancels the backlog.
sealed class BondCare
{
    double first, last, rest, water;
    double active, arrival, welcome;
    readonly Dictionary<string, int> previews = new Dictionary<string, int>();
    readonly Random random = new Random();

    public void Reset()
    {
        first = last = water = rest = active = arrival = 0;
    }

    public Reaction? Due(BondState state, Settings set, DateTime local, double now, double idle, bool safe)
    {
        if (!set.water) water = 0;
        if (!set.rest) rest = 0;
        if (!set.mood) active = arrival = 0;
        if (idle >= 180 || now - last >= 180 || now < last) first = rest = water = 0;
        if (set.mood)
        {
            if (idle < 2)
            {
                if (active != 0 && now - active >= 600 && now - welcome >= 1800) arrival = now;
                active = now;
            }
            if (arrival != 0 && (now - arrival > 16 || now < arrival)) arrival = 0;
            if (arrival != 0 && safe && now - arrival >= 0.8)
            {
                arrival = 0;
                welcome = now;
                return Reaction.Welcome;
            }
        }
        if (!set.rest && !set.water && !set.night) { first = last = 0; return null; }
        if (idle >= 4) return null;
        last = now;
        if (first == 0) first = now;
        bool night = local.Hour >= 23 || local.Hour < 5;
        if (night) rest = water = 0;
        else
        {
            if (set.rest && rest == 0) rest = now + 45 * 60;
            if (set.water && water == 0) water = now + 60 * 60;
        }
        if (now < state.lastDelivery) state.lastDelivery = now;
        if (!safe || now - state.lastDelivery < 12 * 60) return null;
        Reaction result;
        if (night)
        {
            int evening = Bond.Day(local.Hour < 5 ? local.AddDays(-1) : local);
            if (!set.night || state.lastNight == evening || now - first < 60) return null;
            state.lastNight = evening;
            result = Reaction.Night;
        }
        else if (rest > 0 && now >= rest && (water == 0 || rest <= water))
        {
            rest = now + 45 * 60;
            result = Reaction.Rest;
        }
        else if (water > 0 && now >= water)
        {
            water = now + 60 * 60;
            result = Reaction.Water;
        }
        else return null;
        state.lastDelivery = now;
        return result;
    }

    // One complete shuffle per language and prompt. The previous line goes at the
    // end of the saved list to avoid a repeat when crossing into a new shuffle.
    public string Line(BondState state, Reaction kind, bool preview)
    {
        string group = kind.ToString().ToLowerInvariant();
        string language = Lang.Now.id, key = language + "." + group;
        bool reminder = kind == Reaction.Water || kind == Reaction.Rest || kind == Reaction.Night;
        string[] lines = null;
        if (reminder && !phrases.TryGetValue(key, out lines))
        {
            key = "en." + group;
            lines = phrases[key];
        }
        int count = reminder ? lines.Length : 4;
        int index;
        if (preview)
        {
            previews.TryGetValue(key, out index);
            previews[key] = (index + 1) % count;
        }
        else
        {
            if (!state.order.TryGetValue(key, out var order) || order == null || order.Count > count ||
                order.Any(i => i < 0 || i >= count) || order.Distinct().Count() != order.Count)
                state.order[key] = order = new List<int>();
            int last = order.Count == 0 ? -1 : order[order.Count - 1];
            if (last != -1) order.RemoveAt(order.Count - 1);
            if (order.Count == 0)
            {
                for (int i = 0; i < count; i++) order.Insert(random.Next(i + 1), i);
                int swap = last < 0 ? order.IndexOf(0) : order[0] == last ? 1 : 0;
                int tmp = order[0]; order[0] = order[swap]; order[swap] = tmp;
            }
            index = order[0]; order.RemoveAt(0); order.Add(index);
        }
        return reminder ? lines[index] : Lang.L("care." + group + "." + index);
    }

    // Same built-in lines as Sources/CareSchedule.swift.
    static readonly Dictionary<string, string[]> phrases = new Dictionary<string, string[]> {
        ["zh-Hans.water"] = new[] {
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
        },
        ["zh-Hans.rest"] = new[] {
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
        },
        ["zh-Hans.night"] = new[] {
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
        },
        ["en.water"] = new[] {
                "Mew, fancy a sip of water with me?",
                "My bowl’s full. How’s your glass?",
                "I’ve had a drink. Your turn!",
                "Refill time? I’ll guard the keyboard.",
                "Two tiny sips for me. How about you?",
                "Psst, is your water within paw’s reach?",
                "One little water break, please?",
                "I’m off to my water bowl. Join me?"
        },
        ["en.rest"] = new[] {
                "Mew, stretch with me?",
                "Let’s look out the window for a bit.",
                "My paws need a rest. How about yours?",
                "Fancy a stroll around the room?",
                "Let your shoulders drop a little.",
                "Rest your eyes. I’ll keep watch.",
                "I’m getting up. Come along?",
                "Time for a big cat stretch!"
        },
        ["en.night"] = new[] {
                "Mew, it’s late. Let’s get some sleep.",
                "I saved you half the pillow.",
                "One last save, then bed?",
                "I’m keeping your spot warm.",
                "Three yawns already. Lights out?",
                "Time to curl up. Good night!",
                "Shall we leave the rest for tomorrow?",
                "My eyes are closing. Yours too?"
        },
        ["ja.water"] = new[] {
                "にゃあ、一緒にお水を飲もう？",
                "ぼくは飲んだよ。次はきみの番！",
                "コップのお水、まだあるかにゃ？",
                "お水をくんできてね。ここで待ってるよ。",
                "ひとくち、ごくん。きみもどうぞ。",
                "お水、手の届くところにある？",
                "お水休憩にしようにゃ。",
                "ぼくもお水を飲みに行くよ。"
        },
        ["ja.rest"] = new[] {
                "にゃ～、一緒にのびをしよう。",
                "ちょっと窓の外を見てみようよ。",
                "手を休めよう。ぼくも肉球を休めるね。",
                "部屋をひとまわりしない？",
                "肩の力をふっと抜いてみて。",
                "目を閉じていいよ。ぼくが見てるから。",
                "そろそろ立ち上がってみようか。",
                "ちょっとひと休みしようにゃ。"
        },
        ["ja.night"] = new[] {
                "もう遅いにゃ。そろそろ寝よう？",
                "まくら、半分あけておいたよ。",
                "保存したら、お布団に行こうね。",
                "お布団、あっためておいたにゃ。",
                "あくびが三つ。もう寝る時間だよ。",
                "丸くなって、おやすみにゃ。",
                "続きは明日にしようよ。",
                "まぶたが重いよ。きみも眠い？"
        },
        ["fr.water"] = new[] {
                "Miaou, on boit un peu d’eau ?",
                "Ma gamelle est pleine. Et ton verre ?",
                "J’ai bu. À ton tour !",
                "Va remplir ton verre, je garde le clavier.",
                "Une petite gorgée avec moi ?",
                "Ton eau est à portée de patte ?",
                "On fait une pause pour boire ?",
                "Je vais boire un coup. Tu viens ?"
        },
        ["fr.rest"] = new[] {
                "Miaou, on s’étire ensemble ?",
                "Viens voir ce qui se passe dehors.",
                "Je repose mes pattes. Et toi, tes mains ?",
                "On fait le tour de la pièce ?",
                "Tu peux relâcher un peu les épaules.",
                "Ferme les yeux, je monte la garde.",
                "Je me lève. Tu viens ?",
                "Une petite pause avec moi ?"
        },
        ["fr.night"] = new[] {
                "Miaou, il est tard. Au lit ?",
                "Je t’ai laissé la moitié de l’oreiller.",
                "On sauvegarde et on va dormir ?",
                "Ta place est bien au chaud.",
                "Trois bâillements déjà. On éteint ?",
                "Je me mets en boule. Bonne nuit !",
                "On finit demain ?",
                "Mes yeux se ferment. Les tiens aussi ?"
        },
        ["es.water"] = new[] {
                "Miau, ¿bebemos un poco de agua?",
                "Mi cuenco está lleno. ¿Y tu vaso?",
                "Yo ya bebí. ¡Te toca!",
                "Ve a llenar el vaso. Yo cuido el teclado.",
                "¿Un sorbito conmigo?",
                "¿Tienes agua a mano?",
                "¿Hacemos una pausa para beber?",
                "Voy a por agua. ¿Me acompañas?"
        },
        ["es.rest"] = new[] {
                "Miau, ¿nos estiramos juntos?",
                "Ven a mirar por la ventana.",
                "Descanso las patitas. ¿Y tú las manos?",
                "¿Damos una vuelta por la habitación?",
                "Suelta un poquito los hombros.",
                "Cierra los ojos. Yo vigilo.",
                "Me voy a levantar. ¿Vienes?",
                "¿Un descansito conmigo?"
        },
        ["es.night"] = new[] {
                "Miau, ya es tarde. ¿Nos vamos a dormir?",
                "Te guardé media almohada.",
                "¿Guardamos el trabajo y nos vamos a la cama?",
                "Te dejé la cama calentita.",
                "Ya bostecé tres veces. ¿Apagamos la luz?",
                "Me hago una bolita. ¡Buenas noches!",
                "¿Dejamos el resto para mañana?",
                "Se me cierran los ojos. ¿A ti también?"
        },
    };
}
