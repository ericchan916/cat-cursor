using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;

/// Lives on the cursor thread. The popup is always click-through and never takes focus.
sealed class SpeechBubble : IDisposable
{
    Layer layer;
    double left, duration, scale;
    string line, category;
    public void Cancel(string key) { if (key == category) Hide(); }
    int width, height;
    bool below;
    public bool Visible => left > 0;

    public void Say(string text, Reaction cue)
    {
        if (string.IsNullOrWhiteSpace(text)) { Hide(); return; }
        category = cue == Reaction.Water ? "water" : cue == Reaction.Rest ? "rest" :
                   cue == Reaction.Night ? "night" : "mood";
        line = text;
        left = duration = cue == Reaction.Tired ? 1.65 : cue == Reaction.Sulk ? 2.5 : 4.0;
        scale = 0;
    }
    public void Hide()
    {
        if (Visible) layer?.Show(false);
        left = 0;
    }
    public void Dispose() => layer?.Dispose();

    internal static Rectangle Place(Rectangle work, Point foot, double zoom, Size size, out bool under)
    {
        int x = foot.X - size.Width / 2, top = foot.Y - (int)Math.Ceiling(130 * zoom) - size.Height;
        under = top < work.Top;
        int y = under ? foot.Y + (int)Math.Ceiling(35 * zoom) : top;
        return new Rectangle(Math.Max(work.Left, Math.Min(work.Right - size.Width, x)),
                             Math.Max(work.Top, Math.Min(work.Bottom - size.Height, y)), size.Width, size.Height);
    }
    public void Update(double dt, double dpi, double zoom, P2 pos, double fade)
    {
        if (left <= dt || fade < 0.01) { Hide(); return; }
        left -= dt;
        var foot = new Point((int)Math.Round(pos.x * dpi), (int)Math.Round(-pos.y * dpi));
        var screen = new Native.MONITORINFO { size = 40 };
        if (!Native.GetMonitorInfo(Native.MonitorFromPoint(new Native.POINT { x = foot.X, y = foot.Y }, 2), ref screen)) return;
        var r = screen.work;
        var area = Rectangle.FromLTRB(r.l, r.t, r.r, r.b);
        bool dirty = scale != dpi;
        if (dirty)
        {
            if (layer == null) layer = new Layer(false);
            scale = dpi;
            var size = Measure(line, (float)dpi);
            width = size.Width; height = size.Height;
        }
        var box = Place(area, foot, zoom, new Size(width, height), out bool under);
        if (dirty || under != below)
        {
            below = under;
            var canvas = layer.Canvas(width, height);
            canvas.Clear();
            using (var g = Graphics.FromImage(canvas.bmp)) Draw(g, box.Size, (float)dpi, below, line);
        }
        double alpha = Math.Min(Math.Min((duration - left) / 0.13, left / 0.22), 1) * fade;
        layer.Present(box.X, box.Y, alpha);
        if (dirty) { layer.Show(true); layer.Raise(); }
    }

    static Font Face(float scale)
    {
        string family = Lang.Now.id == "zh-Hans" ? "Microsoft YaHei UI" : Lang.Now.id == "ja" ? "Yu Gothic UI" : "Segoe UI";
        return new Font(family, 14 * scale, FontStyle.Regular, GraphicsUnit.Pixel);
    }
    static StringFormat Lines() => new StringFormat
    {
        Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center,
        Trimming = StringTrimming.EllipsisCharacter, FormatFlags = StringFormatFlags.LineLimit
    };
    internal static Size Measure(string text, float dpi)
    {
        using (var probe = new Bitmap(1, 1))
        using (var g = Graphics.FromImage(probe))
        using (var f = Face(dpi))
        using (var fmt = Lines())
        {
            g.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
            // A short sentence stays together. For longer lines use two similar
            // widths instead of leaving one or two characters on a line alone.
            float single = g.MeasureString(text, f).Width;
            float limit = single <= 300 * dpi ? 304 * dpi : Math.Min(300 * dpi, single * .57f);
            var size = g.MeasureString(text, f, (int)limit, fmt);
            return new Size((int)Math.Ceiling(size.Width + 44 * dpi), (int)Math.Ceiling(Math.Min(80 * dpi, size.Height) + 40 * dpi));
        }
    }
    internal static void Draw(Graphics g, Size size, float d, bool under, string text)
    {
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
        float w = size.Width, h = size.Height;
        var box = new RectangleF(3 * d, (under ? 10 : 3) * d, w - 6 * d, h - 15 * d);
        float l = box.Left, r = box.Right, t = box.Top, b = box.Bottom, a = 31 * d, x = w / 2;
        using (var outline = new GraphicsPath())
        using (var fill = new SolidBrush(Style.Rgb(Model.Red ? "FFF6E9" : "FFFAE4")))
        using (var edge = new Pen(Style.Rgb(Model.Red ? "D59285" : "CCA34C"), 1.25f * d) { LineJoin = LineJoin.Round })
        using (var shade = new SolidBrush(Color.FromArgb(38, 52, 29, 19)))
        using (var ink = new SolidBrush(Style.Rgb("452821")))
        using (var font = Face(d))
        using (var fmt = Lines())
        {
            outline.AddArc(l, t, a, a, 180, 90);
            if (under) outline.AddLines(new[] { new PointF(x - 8*d, t), new PointF(x, t-7*d), new PointF(x + 8*d, t) });
            outline.AddArc(r-a, t, a, a, 270, 90);
            outline.AddArc(r-a, b-a, a, a, 0, 90);
            if (!under) outline.AddLines(new[] { new PointF(x + 8*d, b), new PointF(x, b+7*d), new PointF(x - 8*d, b) });
            outline.AddArc(l, b-a, a, a, 90, 90);
            outline.CloseFigure();
            var state = g.Save(); g.TranslateTransform(0, 2*d); g.FillPath(shade, outline); g.Restore(state);
            g.FillPath(fill, outline); g.DrawPath(edge, outline);
            box.Inflate(-10*d, -4*d);
            g.DrawString(text, font, ink, box, fmt);
        }
    }
}
