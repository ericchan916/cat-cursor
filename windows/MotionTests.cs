using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using static M;

/// Exercise the actual rig, Windows renderer and sticker path. The contact sheet
/// is kept with the CI screenshots only, never in a user's profile.
static class MotionTests
{
    public static void Run(string dir, Action<string,bool> check)
    {
        Directory.CreateDirectory(dir);
        var a = new Animator();
        var cat = Style.Builtins[3];
        var motion = new BondMotion(false);
        BondMotion.Frame At(Reaction r, double seconds)
        {
            motion.Reset(); motion.Play(r, 4); motion.Step(seconds);
            return motion.Sample(a, cat);
        }
        var wave = At(Reaction.Wave,.55);
        check("celebration reaches beyond cheeks", wave.pose.fl.y > 34 && wave.pose.fr.y < -34 &&
              wave.pose.fl.z > 56 && wave.pose.fr.z > 56 && wave.eyes == EyeMode.happy);
        var first = At(Reaction.Jump,.445).pose;
        var down = At(Reaction.Jump,.72).pose;
        var second = At(Reaction.Jump,1.045).pose;
        check("two hops land in between and alternate paws", first.lift > 17 && down.lift < .1f && second.lift > 28 &&
              first.fl.z > first.fr.z && second.fl.z < second.fr.z && down.squash < 0);
        check("wind up, full turn, settle", At(Reaction.Spin,.23).spin < -.2f &&
              At(Reaction.Spin,.72).spin > 2.9f && At(Reaction.Spin,1.23).spin > 6);
        var tired = At(Reaction.Tired,.49);
        var sulk = At(Reaction.Sulk,.60);
        var peek = At(Reaction.Sulk,1.56);
        check("shake paws, pout, peek back", abs(tired.pose.fl.z-tired.pose.fr.z) > 8 &&
              sin(sulk.heading) > .8f && peek.pose.headYaw < -.95f && peek.eyes == EyeMode.open);
        motion.Play(Reaction.Forgive, 3);
        var blend = motion.Sample(a, cat);
        motion.Step(.45);
        check("a pat smooths the transition back to a nuzzle", abs(blend.heading-peek.heading) < .01f &&
              motion.Sample(a, cat).pose.head.y > 15);
        motion.Step(1);
        var returned = motion.Sample(a, cat);
        check("the animator was not modified", !motion.Active && returned.pose.Equals(Pose.Rest) &&
              returned.heading == a.heading && a.act == Act.idle && a.time == 0);
        motion.Play(Reaction.Pet, 3); motion.Step(.45);
        var pet = motion.Sample(a, cat);
        motion.Play(Reaction.Pet, 3); motion.Step(.45);
        check("alternate cheek and paw", pet.pose.head.y > 15 && motion.Sample(a, cat).pose.fl.z > 45);
        check("yarn bow", At(Reaction.Yarn,.48).pose.chest.z < 21);
        var middle = At(Reaction.Jump,1.045);
        motion.Interrupt();
        check("interrupt starts at displayed pose", motion.Sample(a, cat).pose.Equals(middle.pose));
        motion.Step(.13);
        check("interrupt returns in under 130ms", !motion.Active && motion.Sample(a, cat).pose.Equals(a.pose));
        var reduced = new BondMotion(true);
        reduced.SetLook(1,1); reduced.Play(Reaction.Spin,5); reduced.Step(.34);
        var calm = reduced.Sample(a,cat);
        check("reduced motion leaves the rig still", calm.pose.Equals(a.pose) && calm.heading == a.heading && calm.spin == 0);
        motion.Reset(); motion.SetLook(.8f,.5f); motion.Step(.4);
        check("look toward the pointer", motion.Sample(a,cat).pose.headYaw > .3f);
        motion.SetLook(0,0); motion.Step(1);
        check("look relaxes to neutral", motion.Sample(a,cat).pose.Equals(a.pose));

        var large = Style.Builtins[7].Copy();
        large.chub = 1.35f; large.head = 1.25f; large.ears = 1.5f; large.outlineWidth = 2; large.accessory = Accessory.santa;
        var dog = Style.Builtins[9].Copy();
        dog.head = 1.25f; dog.ears = 1.5f; dog.tail = 1.3f; dog.chub = 1.35f;
        var fox = Style.Builtins[6].Copy();
        fox.head = 1.25f; fox.chub = 1.35f; fox.tail = 1.3f; fox.fluff = 3;
        foreach (var style in new[] { cat, large, dog, fox })
        {
            bool fits = true, fur = true;
            foreach (var reaction in new[] { Reaction.Pet, Reaction.Jump, Reaction.Spin, Reaction.Wave,
                                             Reaction.Welcome, Reaction.Tired, Reaction.Yarn })
            {
                motion.Reset(); motion.Play(reaction,5);
                for (int i=0; i<260 && motion.Active; ++i)
                {
                    motion.Step(1.0/60);
                    var frame = motion.Sample(a,style);
                    var f = Rig.Build(frame.pose, style, frame.heading, frame.eyes, -1, i/60f);
                    float k = BondMotion.Camera(f);
                    bool Fits(V4 v)
                    {
                        float x = (v.x-Rig.OriginX)*k + Rig.OriginX, y = (v.y-Rig.OriginY)*k + Rig.OriginY;
                        float r = (v.w + f.u.p1.y)*k;
                        return x >= r && y >= r && x+r <= Rig.CanvasW && y+r <= Rig.CanvasH;
                    }
                    foreach (var q in f.prims) fits &= Fits(q.a) && Fits(q.b);
                    fur &= f.u.fur.Equals(Style.Vec(style.fur)) && f.u.fur2.Equals(Style.Vec(style.fur2)) &&
                           f.u.acc.Equals(Style.Vec(style.accessoryColor));
                }
            }
            check(style.id + " motion fits rig canvas", fits);
            check(style.id + " keeps coat and accessory colours", fur);
        }

        var frames = new (Reaction action,double t)[] {
            (Reaction.Wave,.55), (Reaction.Jump,.445), (Reaction.Jump,1.045), (Reaction.Spin,.72),
            (Reaction.Tired,.49), (Reaction.Sulk,.6), (Reaction.Sulk,1.56), (Reaction.Forgive,.55)
        };
        var styles = new[] { cat, Style.Builtins[0], large, dog, fox, Style.Builtins[11] };
        const int w = 240, h = 220;
        using (var sheet = new Bitmap(frames.Length*w, styles.Length*h))
        using (var g = Graphics.FromImage(sheet))
        using (var surface = new Surface(w,h))
        {
            g.Clear(Style.Rgb("F6EBDB"));
            bool clear = true;
            for (int row=0; row<styles.Length; ++row)
            for (int col=0; col<frames.Length; ++col)
            {
                motion.Reset(); motion.Play(frames[col].action, (col%5)+1); motion.Step(frames[col].t);
                Still.Live(surface, a, styles[row], 1, motion:motion);
                Native.GdiFlush();
                g.DrawImageUnscaled(surface.bmp, col*w, row*h);
                for (int x=0; x<w; x++)
                    clear &= surface.bmp.GetPixel(x,0).A < 64 && surface.bmp.GetPixel(x,h-1).A < 64;
                for (int y=0; y<h; y++)
                    clear &= surface.bmp.GetPixel(0,y).A < 64 && surface.bmp.GetPixel(w-1,y).A < 64;
            }
            check("no opaque pixels clipped at the render edges", clear);
            sheet.Save(Path.Combine(dir, "affinity-motion.png"), ImageFormat.Png);
        }
    }
}
