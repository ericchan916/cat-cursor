using System;
using System.Drawing;
using System.Runtime.InteropServices;
using static M;

/// One per presentation surface. The real cursor keeps following its own animator,
/// including while a celebration, a paw shake or a change of direction is visible.
sealed class BondMotion
{
    enum Move { Cheer, Hop, Twirl, Nuzzle, HighFive, Bow, Pout, None }
    static readonly float[] Seconds = { 1.26f, 1.60f, 1.54f, 1.04f, .97f, 1.02f, 4.15f, 0 };
    Move move = Move.None;
    float time, duration, settle, turn;
    int level;
    bool nextPaw, reduced, moodAction;
    public void CancelMood()
    {
        if (moodAction) Interrupt();
    }
    readonly bool? reduceOverride;
    Frame? last, previous;
    V2 look, target;
    bool Celebrating => move == Move.Cheer || move == Move.Hop || move == Move.Twirl;
    public bool Active => move != Move.None || previous.HasValue;

    [DllImport("user32.dll", EntryPoint = "SystemParametersInfoW")]
    static extern bool SystemParametersInfo(uint action, uint param, out int value, uint flags);
    static bool Reduced() => SystemParametersInfo(0x1042, 0, out int on, 0) && on == 0;  // SPI_GETCLIENTAREAANIMATION

    public BondMotion(bool? reducedMotion = null)
    {
        reduceOverride = reducedMotion;
        reduced = reduceOverride ?? Reduced();
    }

    public void Reset()
    {
        move = Move.None; previous = last = null; nextPaw = false;
        look = target = default;
    }

    public void SetLook(float x, float y) => target = new V2(clamp(x,-1,1), clamp(y,-1,1));

    public void Interrupt()
    {
        if (move == Move.None) return;
        previous = reduced ? null : last;
        move = Move.None;
        settle = turn = 0;
    }

    public void Play(Reaction reaction, int level)
    {
        bool celebration = reaction == Reaction.Wave || reaction == Reaction.Jump || reaction == Reaction.Spin;
        if (Celebrating && !celebration) return;
        moodAction = reaction == Reaction.Tired || reaction == Reaction.Sulk ||
                     reaction == Reaction.Welcome || reaction == Reaction.Forgive;
        bool continuing = move == Move.Pout && reaction == Reaction.Sulk;
        Interrupt();
        reduced = reduceOverride ?? Reduced();
        if (reduced || continuing) previous = null;
        this.level = Math.Max(1, level);
        switch (reaction)
        {
            case Reaction.Wave: move = Move.Cheer; break;
            case Reaction.Jump: move = Move.Hop; break;
            case Reaction.Spin: move = Move.Twirl; break;
            case Reaction.Pet: move = nextPaw ? Move.HighFive : Move.Nuzzle; nextPaw = !nextPaw; break;
            case Reaction.Yarn: move = Move.Bow; break;
            case Reaction.Tired: case Reaction.Sulk: move = Move.Pout; break;
            case Reaction.Welcome: move = Move.HighFive; break;
            case Reaction.Forgive: move = Move.Nuzzle; break;
            default: return; // care messages have their own bubble
        }
        duration = reduced ? .82f : Seconds[(int)move];
        // A single, continuous performance. The second line of dialogue arrives
        // as the paws come to rest, before the character peeks over its shoulder.
        time = !reduced && reaction == Reaction.Sulk ? 1.65f : 0;
    }

    public void Step(double dt)
    {
        float delta = max(0, (float)dt);
        if (!reduced && (target.x != look.x || target.y != look.y))
        {
            float ease = 1 - (float)Math.Exp(-12 * delta);
            look.x += (target.x - look.x) * ease; look.y += (target.y - look.y) * ease;
            if (abs(target.x - look.x) + abs(target.y - look.y) < .001f) look = target;
        }
        if (previous.HasValue && (settle += delta / .105f) >= 1) previous = null;
        if (move != Move.None && (time += delta) >= duration) { move = Move.None; previous = last = null; }
    }

    internal struct Frame
    {
        public Pose pose;
        public float heading, weight, spin;
        public EyeMode eyes;
    }

    // Pose is all floats, with the same sequential layout used by Pose.Spring.
    static unsafe Pose Blend(Pose from, Pose to, float k)
    {
        if (k <= 0) return from;
        if (k >= 1) return to;
        float roll = from.rollY + wrapAngle(to.rollY - from.rollY) * k;
        float* p = (float*)&from, q = (float*)&to;
        for (int i = 0; i < sizeof(Pose) / sizeof(float); ++i) p[i] += (q[i] - p[i]) * k;
        from.rollY = roll;
        return from;
    }

    internal Frame Sample(Animator a, Style s)
    {
        var f = new Frame { pose = a.pose, heading = a.heading + a.spin, eyes = a.eyes };
        if (reduced) return f;
        if (a.act == Act.idle || a.act == Act.sit)
        {
            f.pose.headYaw += .48f * look.x; f.pose.headRoll += .14f * look.x;
            f.pose.headPitch += .22f * look.y; f.pose.head.z += 1.2f * look.y;
        }
        if (move != Move.None && time > 0) f = Gesture(f, s, time / duration);
        if (previous is Frame start)
        {
            float k = .32f * settle + .68f * smooth(settle);
            turn += wrapAngle(f.heading - start.heading - turn);
            f.pose = Blend(start.pose, f.pose, k);
            f.heading = start.heading + k * turn;
            if (k < .4f) f.eyes = start.eyes;
            f.weight = start.weight + k * (f.weight - start.weight);
            f.spin = start.spin + k * wrapAngle(f.spin - start.spin);
        }
        last = f;
        return f;
    }

    // Match the Mac rig's normalized timing. A span has an eased entry,
    // a hold, and an eased exit, independently for each set of joints.
    Frame Gesture(Frame f, Style s, float u)
    {
        float span(float a, float b, float c, float d) => smooth((u-a)/(b-a)) * smooth((d-u)/(d-c));
        Pose p = Pose.Rest;
        float weight = span(0,.18f,.80f,1), twist = 0, smile = 0, phase = 2 * PI * u;
        EyeMode expression = EyeMode.happy;
        if (Celebrating)
        {
            bool twice = move == Move.Hop, spin = move == Move.Twirl, second = twice && u >= .455f;
            float launch = twice ? (second ? .51f : .155f) : .20f;
            float land = twice ? (second ? .798f : .40f) : (spin ? .74f : .674f);
            float flight = clamp01((u-launch)/(land-launch)), arc = 4 * flight * (1-flight);
            float arms = span(launch-.035f, launch+.114f, land-.115f, land+.018f);
            float reload = twice ? span(.40f,.447f,.452f,.51f) : 0;
            float finish = twice ? .798f : land;
            float cushion = span(finish,finish+.055f,finish+.057f,finish+.147f);
            float rebound = span(finish+.055f,finish+.138f,finish+.142f,finish+.21f);
            float lag = span(finish-.002f,finish+.060f,finish+.068f,finish+.148f)
                      + (twice ? .68f * span(.398f,.452f,.458f,.535f) : 0);
            float push = span(launch-.04f,launch+.018f,launch+.028f,launch+.10f);
            float crouch = (twice ? span(0,.071f,.080f,.155f) : span(.012f,.113f,.119f,.20f))
                         + .74f * reload + .82f * cushion;
            float reach = (twice ? (second ? -1 : 1) : 0) * arms;
            float up = (twice ? 46 : 57.5f) * arms;
            float spread = 31 * arms + 8 * sin(arms * PI);
            float wave = twice ? 0 : 2.4f * arms * sin(phase * 3);

            // Plant the feet before compressing the torso. Sweep paws out past
            // the cheeks before lifting; alternate the lead paw on the two hops.
            weight = span(0,twice ? .122f : .17f,finish+.054f,1);
            p.lift = (twice ? (second ? 29 : 18) : (spin ? 31 : 28)) * arc;
            p.squash = .048f * arc - .087f * crouch + .017f * rebound;
            p.hip += new V3(8*arms,-3*reach,-7*arms-6*crouch);
            p.chest += new V3(-5*arms,4*reach,9*arms-9*crouch);
            p.head += new V3(-7*arms,5*reach,10*arms-10*crouch);
            p.fl += new V3(-6*arms,spread+5*reach,up+9*reach+wave);
            p.fr += new V3(-6*arms,-spread+5*reach,up-9*reach-wave);
            p.hl += new V3(15*arms,8*arms,1.5f*arms-2*reach);
            p.hr += new V3(15*arms,-8*arms,1.5f*arms+2*reach);
            p.headRoll = -.31f*reach + .105f*sin(phase*2)*arc;
            p.headPitch += .25f*arms - .12f*crouch - .046f*lag + .041f*rebound;
            p.earBack = .33f*crouch + .28f*arc + .19f*push + .30f*lag;
            p.mouth = .96f*arms;
            p.tailUp = .7f + .26f*crouch - .46f*arms + .21f*lag - .10f*rebound;
            p.tailSide = -.95f + .29f*sin(phase*1.5f);
            p.tailCurl = .16f + .085f*sin(phase*2-.8f);
            smile = twice ? span(.13f,.2f,.81f,.88f) : span(launch-.025f, launch+.045f, land+.012f, land+.083f);
            if (spin)
            {
                float wind = span(0,.144f,.158f,.30f);
                twist = 2 * PI * smooth(flight) - .44f*wind + .18f*cushion;
                p.headYaw = -.41f*sin(2*PI*flight) + .34f*wind;
                p.headRoll += .18f*arc;
                p.tailSide += 1.95f*arc; p.tailSideCurl = .15f*arc;
                p.hl.x -= 10*arms; p.hr.x += 8*arms;
            }
        }
        else if (move == Move.Pout)
        {
            float shake = span(.03f,.095f,.265f,.355f), away = span(.34f,.495f,.79f,.945f);
            float peek = span(.649f,.755f,.805f,.91f), flinch = span(.579f,.611f,.618f,.656f);
            float wave = sin(phase*10.5f)*shake;
            weight = span(0,.072f,.936f,1);
            p.hip = new V3(-9,0,18); p.chest = new V3(4,0,36);
            p.hl = new V3(3,11,5); p.hr = new V3(3,-11,5);
            p.fl = new V3(14+14*shake,7+12*shake,5+20*shake+9*wave);
            p.fr = new V3(14+14*shake,-7-12*shake,5+20*shake-9*wave);
            p.head = new V3(9,0,60+1.8f*wave-4*away+3*shake);
            p.earBack = .50f*shake + .36f*away - .2f*peek + .24f*flinch;
            p.headRoll = -.17f*wave + .27f*peek;
            p.headPitch = .16f + .18f*shake + .25f*peek;
            p.headYaw = -peek - .1f*flinch;
            p.mouth = shake*(.4f + .22f*sin(phase*9));
            p.tailUp = .40f + .25f*peek;
            p.tailSide = (.68f-.32f*away)*sin(phase*3.7f) + .25f*flinch;
            p.tailSideCurl = .18f*sin(phase*3.7f-.9f); p.tailCurl = .06f;
            twist = 2.84f*away - .90f*peek;
            expression = EyeMode.closed;
            smile = span(.04f,.096f,.39f,.45f) + span(.639f,.654f,.661f,.676f);
        }
        else if (move == Move.Bow)
        {
            float k = span(.032f,.334f,.68f,.93f), wiggle = sin(phase*2.75f-.9f)*k;
            twist = .7f*k;
            p.hip += new V3(3*k,7*wiggle,5*k);
            p.chest += new V3(4,0,-15)*k;
            p.head += new V3(k,-2*wiggle,-17*k+1.1f*wiggle);
            p.fl += new V3(22,7,0)*k; p.fr += new V3(22,-7,0)*k;
            p.headYaw = -.47f*k; p.headPitch += .18f*k; p.headRoll = -.13f*wiggle;
            p.tailUp += .27f*k; p.tailSide = -.62f*wiggle; p.tailSideCurl = .25f*k;
            p.tailCurl += .064f*wiggle; p.earBack = .31f*k;
            smile = span(.588f,.67f,.707f,.826f);
        }
        else
        {
            p.hip = new V3(-8,0,17); p.chest = new V3(4,0,38); p.head = new V3(9,0,63);
            p.fl = new V3(12,6,5); p.fr = new V3(12,-6,5);
            p.hl = new V3(5,11,5); p.hr = new V3(5,-11,5);
            p.hipR = 18; p.tailBase = new V3(-13,0,-10);
            p.tailUp = .08f+.14f*sin(phase); p.tailSide = -1.12f; p.tailSideCurl = -.19f;
            p.tailCurl = .18f+.075f*sin(phase-.6f);
            if (move == Move.Nuzzle)
            {
                float lean = span(.08f,.35f,.64f,.928f), rub = span(.31f,.55f,.598f,.84f);
                p.chest += new V3(3,10,-1)*lean;
                p.head += new V3(6*lean,18*lean,11*rub-7*lean);
                p.headRoll = .33f*lean - .83f*rub; p.headPitch += .07f*lean + .23f*rub;
                p.headYaw = -.28f*lean; p.earBack = .43f*lean + .23f*span(.53f,.62f,.633f,.78f);
                p.tailCurl += .085f*rub; p.tailSideCurl += .16f*span(.4f,.68f,.72f,.944f);
                smile = span(.15f,.304f,.65f,.815f); expression = EyeMode.closed;
            }
            else
            {
                float k = span(.108f,.34f,.704f,.899f), wave = sin((u-.276f)*8*PI)*k;
                p.fl += new V3(-5*k,32*k+4*wave+8*sin(k*PI),53*k-8*wave);
                p.chest += new V3(2,-1,3)*k;
                p.head += new V3(7*k,-6*k,3*k+2*wave);
                p.headRoll = .32f*k+.075f*wave; p.headPitch += .16f*k;
                p.mouth = .69f*k; p.earBack = .35f*span(.57f,.65f,.67f,.78f);
                smile = span(.282f,.36f,.64f,.746f);
            }
        }
        p.eyeOpen = 1-smile;
        f.heading = wrapAngle(f.heading + wrapAngle(-PI/2-f.heading)*weight + twist);
        f.spin = twist; f.weight = weight;
        if (weight >= .5f) f.eyes = smile > .7f ? expression : EyeMode.open;
        f.pose = Blend(f.pose, p, weight);
        if (s.animal != Animal.picture) Fit(ref f.pose, s, weight);
        return f;
    }

    // Make space for the selected face, ears, neckwear and fluffy tail. Do not
    // recolour or edit the style; the normal rig and shader handle every frame.
    static void Fit(ref Pose p, Style s, float weight)
    {
        float head = clamp01((s.head-1)*4), wide = clamp01((s.chub-1)/.35f);
        float bow = weight*smooth((p.fl.x-25)/10)*smooth((24-p.chest.z)/5);
        float shake = weight*smooth((p.fl.x-17)/9)*smooth((p.chest.z-29)/5);
        p.head.z += (6*bow + 4*shake)*head;
        if (s.animal == Animal.dog)
        {
            float floppy = clamp01((s.ears-1)*2), lean = weight*smooth((p.head.y-6)/12);
            p.earBack += (.5f*bow + .35f*shake)*floppy;
            p.headRoll *= 1-.93f*lean*floppy;
            p.head.z += (7*lean + (3+6*(1-head))*bow + 8*shake*(1-head))*floppy;
        }
        float left = weight*smooth((p.fl.y-20)/14), right = weight*smooth((-p.fr.y-20)/14);
        float lifted = max(left,right);
        p.fl.y += 6*max(head,wide)*left; p.fr.y -= 6*max(head,wide)*right;
        p.head.x += 6*head*lifted;
        if (s.animal == Animal.dog)
        {
            p.fl.x -= 11*left; p.fr.x -= 11*right; p.head.x += 3*lifted;
            p.earBack *= 1-lifted; p.headYaw *= 1-.85f*lifted;
        }
        if (s.accessory == Accessory.collar || s.accessory == Accessory.bow)
        {
            float stretch = .20f*p.lift*max(head,wide)*weight;
            p.head.z += stretch; p.lift -= stretch; p.chestR -= 3.5f*wide*lifted;
        }
        float bulk = wide*weight*smooth((p.hip.z-18)/8);
        p.hl.y += 5*bulk; p.hr.y -= 5*bulk; p.hip.z += 3*bulk;
        p.tailBase *= 1+.54f*bulk;
        if (s.animal == Animal.bunny)
        {
            float height = (p.head.z*(1+p.squash)+p.lift)*.9075f;
            float ears = (10+46*s.ears*.94f)*s.head*1.1f;
            float room = Rig.CanvasH-Rig.OriginY-height-3.6f-3.4f*s.outlineWidth;
            float flex = clamp01((ears-room+11)/49)*smooth(weight*2);
            p.earBack += .73f*flex; p.headPitch += .135f*flex; p.lift *= 1-.12f*flex;
        }
    }

    // Even custom long ears or a tail swinging across the edge must fit. Keep
    // the cursor/ground anchor fixed when reducing the camera magnification.
    internal static float Camera(RigFrame f)
    {
        float k = 1, pad = f.u.p1.y + 4;
        void Include(V4 v)
        {
            float x = abs(v.x - Rig.OriginX) + v.w + pad;
            float y = v.y - Rig.OriginY;
            if (x > Rig.OriginX) k = min(k, Rig.OriginX/x);
            float room = y > 0 ? Rig.CanvasH-Rig.OriginY : Rig.OriginY;
            float extent = abs(y) + v.w + pad;
            if (extent > room) k = min(k, room/extent);
        }
        foreach (var p in f.prims) { Include(p.a); Include(p.b); }
        return k;
    }

    public void Draw(Graphics g)
    {
        if (move == Move.None || move == Move.Pout) return;
        float u = time/duration;
        float alpha = smooth(u/.12f) * smooth((1-u)/.2f);
        if (alpha < .01f) return;
        Color Tint(int rgb) => Color.FromArgb((int)(alpha*255), Color.FromArgb(rgb));
        Color white = Tint(0xFFFFFF), pink = Tint(0xF03F6A), rose = Tint(0xFF84A5), yellow = Tint(0xFFB923);
        float rise = reduced ? 0 : 14*smooth(u);
        float pulse = reduced ? 1 : .7f+.34f*alpha+.115f*sin(PI*u*(move == Move.Hop ? 5 : 3));
        Effects.Heart(g, 175, 142+rise, 12*pulse, pink, white);
        if (reduced) return;
        if (level >= 2 || Celebrating) Effects.Heart(g, 68, 153+rise, 9*pulse, rose, white);
        if (level >= 3 || Celebrating)
        {
            Effects.Star(g, 54, 121+rise, 7*pulse, yellow, white);
            Effects.Star(g, 196, 124+rise, 6*pulse, yellow, white);
        }
        if (level >= 4)
        {
            var st = g.Save();
            g.TranslateTransform(201, 159+rise); g.RotateTransform(-21); g.ScaleTransform(pulse,pulse);
            using (var rim = new Pen(white, 2.5f))
            using (var ink = new SolidBrush(rose))
            {
                void Dot(float x, float y, float d)
                {
                    g.DrawEllipse(rim,x-d,y-d,d*2,d*2);
                    g.FillEllipse(ink,x-d,y-d,d*2,d*2);
                }
                Dot(0,-3,5.5f); Dot(-8,1,2.4f); Dot(-3,6,2.6f); Dot(3,6,2.6f); Dot(8,1,2.4f);
            }
            g.Restore(st);
        }
        if (level >= 5)
        {
            for (int i=0; i<8; i++)
            {
                float angle = (i+.5f)*PI/4 + .13f*sin(u*2*PI);
                float x = 120+97*cos(angle), y = 111+87*sin(angle);
                float r = (6+1.4f*sin(angle+u*PI*2))*pulse;
                Effects.Heart(g,x,y,r,i%3==0 ? pink : i%3==1 ? yellow : rose,white);
            }
        }
    }
}
