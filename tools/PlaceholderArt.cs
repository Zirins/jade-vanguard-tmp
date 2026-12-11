using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;

public static class PlaceholderArt
{
    public static void Generate(string directory)
    {
        Directory.CreateDirectory(directory);
        DrawSheet(Path.Combine(directory, "jade_vanguard.png"), "jade");
        DrawSheet(Path.Combine(directory, "shadow_striker.png"), "shadow");
        DrawSheet(Path.Combine(directory, "spirit_mystic.png"), "mystic");
        DrawSheet(Path.Combine(directory, "skeleton.png"), "skeleton");
        DrawSheet(Path.Combine(directory, "cultist.png"), "cultist");
        DrawSheet(Path.Combine(directory, "dragon.png"), "dragon");
    }

    static void DrawSheet(string path, string kind)
    {
        using (var bmp = new Bitmap(1024, 1280, PixelFormat.Format32bppArgb))
        using (var g = Graphics.FromImage(bmp))
        {
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.PixelOffsetMode = PixelOffsetMode.HighQuality;
            g.CompositingQuality = CompositingQuality.HighQuality;
            g.InterpolationMode = InterpolationMode.HighQualityBicubic;
            g.Clear(Color.Transparent);
            for (int row = 0; row < 5; row++)
            {
                for (int col = 0; col < 4; col++)
                {
                    g.ResetTransform();
                    g.TranslateTransform(col * 256f, row * 256f);
                    if (kind == "dragon")
                        DrawDragon(g, row, col);
                    else
                        DrawHumanoid(g, kind, row, col);
                }
            }
            bmp.Save(path, ImageFormat.Png);
        }
    }

    static void DrawHumanoid(Graphics g, string kind, int row, int col)
    {
        float bob = 0f, lean = 0f, arm = 0.2f, drop = 0f, squash = 1f;
        switch (row)
        {
            case 0: bob = new[] { 0f, -6f, 0f, 6f }[col]; break;
            case 1: bob = (col % 2 == 0) ? -3f : 2f; lean = (col % 2 == 0) ? -7f : 8f; arm = 0.45f; break;
            case 2:
                arm = new[] { -0.9f, -0.15f, 1.05f, 0.25f }[col];
                lean = new[] { -12f, -4f, 14f, 3f }[col];
                break;
            case 3: lean = -16f; bob = 6f; squash = 0.9f; arm = -0.4f; break;
            default:
                drop = new[] { 0f, 18f, 40f, 62f }[col];
                lean = new[] { 0f, 16f, 38f, 72f }[col];
                arm = -0.2f;
                break;
        }

        var state = g.Save();
        g.TranslateTransform(128f, 228f - bob + drop);
        g.RotateTransform(lean);
        g.ScaleTransform(1f / squash, squash);

        var pal = Palette.For(kind);
        using (var outline = new Pen(Color.FromArgb(230, 18, 22, 28), 4f))
        using (var body = new SolidBrush(pal.Body))
        using (var shade = new SolidBrush(pal.Shade))
        using (var skin = new SolidBrush(pal.Skin))
        using (var trim = new SolidBrush(pal.Trim))
        using (var trimPen = new Pen(pal.Trim, 7f) { StartCap = LineCap.Round, EndCap = LineCap.Round })
        using (var limb = new Pen(pal.Shade, 16f) { StartCap = LineCap.Round, EndCap = LineCap.Round })
        using (var skinPen = new Pen(pal.Skin, 14f) { StartCap = LineCap.Round, EndCap = LineCap.Round })
        {
            float step = (row == 1) ? ((col % 2 == 0) ? 10f : -8f) : 0f;
            g.DrawLine(limb, -18f, -8f, -26f + step, -58f);
            g.DrawLine(limb, 14f, -8f, 22f - step, -58f);
            g.FillEllipse(shade, -34f, -124f, 68f, 78f);
            g.FillEllipse(body, -32f, -128f, 64f, 74f);
            g.DrawEllipse(outline, -32f, -128f, 64f, 74f);

            if (kind == "jade")
                g.FillEllipse(trim, -16f, -108f, 22f, 22f);
            if (kind == "skeleton")
            {
                using (var rib = new Pen(pal.Shade, 3f))
                {
                    g.DrawArc(rib, -18f, -112f, 36f, 16f, 10f, 160f);
                    g.DrawArc(rib, -16f, -100f, 32f, 14f, 10f, 160f);
                }
            }

            float shoulderY = -108f;
            float reach = 34f + arm * 28f;
            if (kind == "cultist")
                g.DrawLine(skinPen, 8f, shoulderY, 8f - arm * 10f, shoulderY - 46f);
            else
                g.DrawLine(skinPen, 10f, shoulderY, 18f + reach, shoulderY - 8f + arm * 6f);
            g.DrawLine(skinPen, -16f, shoulderY, -36f, shoulderY + 16f);

            var head = new RectangleF(-40f, -196f, 80f, 78f);
            if (kind == "cultist")
            {
                g.FillEllipse(shade, -46f, -210f, 92f, 100f);
                PointF[] hood = { new PointF(0f, -228f), new PointF(48f, -150f), new PointF(-48f, -150f) };
                g.FillPolygon(body, hood);
                g.DrawPolygon(outline, hood);
            }
            else if (kind == "skeleton")
            {
                g.FillEllipse(body, head);
                g.DrawEllipse(outline, head);
                using (var pit = new SolidBrush(Color.FromArgb(230, 42, 36, 34)))
                {
                    g.FillEllipse(pit, 8f, -176f, 16f, 18f);
                    g.FillEllipse(pit, 28f, -176f, 14f, 16f);
                }
            }
            else
            {
                g.FillEllipse(shade, head.X + 6f, head.Y + 8f, head.Width, head.Height);
                g.FillEllipse(skin, head);
                using (var light = new SolidBrush(Color.FromArgb(150, 255, 255, 255)))
                    g.FillEllipse(light, head.X + 16f, head.Y + 10f, 28f, 18f);
                g.DrawEllipse(outline, head);
                using (var eye = new SolidBrush(Color.FromArgb(240, 28, 32, 38)))
                {
                    g.FillEllipse(eye, 6f, -168f, 10f, 12f);
                    g.FillEllipse(eye, 24f, -166f, 9f, 11f);
                }
            }

            if (kind == "jade")
            {
                g.FillEllipse(trim, 24f, -78f, 46f, 58f);
                g.DrawEllipse(outline, 24f, -78f, 46f, 58f);
                g.DrawLine(trimPen, 16f, shoulderY, 20f + reach, shoulderY - 36f);
            }
            else if (kind == "shadow")
            {
                using (var blade = new Pen(Color.FromArgb(255, 186, 176, 210), 5f) { StartCap = LineCap.Round, EndCap = LineCap.Round })
                {
                    g.DrawLine(blade, 12f, shoulderY, 30f + reach, shoulderY - 28f);
                    g.DrawLine(blade, -8f, shoulderY + 4f, 8f + reach * 0.6f, shoulderY + 22f);
                }
            }
            else if (kind == "mystic")
            {
                g.FillEllipse(body, -40f, -120f, 78f, 90f);
                g.DrawEllipse(outline, -40f, -120f, 78f, 90f);
                g.DrawLine(trimPen, -6f, -70f, -6f, -210f);
                int glow = (row == 2 && col == 2) ? 28 : 16;
                g.FillEllipse(trim, -6f - glow / 2f, -214f - glow / 2f, glow, glow);
            }
            else if (kind == "cultist")
            {
                g.FillEllipse(trim, -8f, -168f, 18f, 12f);
                g.DrawLine(trimPen, 20f, -60f, 34f + arm * 20f, -120f);
            }
        }
        g.Restore(state);
    }

    static void DrawDragon(Graphics g, int row, int col)
    {
        float bob = (row == 0) ? new[] { 0f, -5f, 0f, 4f }[col] : 0f;
        float wing = (row == 0 || row == 1) ? new[] { -8f, 10f, -4f, 12f }[col] : 18f;
        float mouth = (row == 2 && col >= 2) ? 1f : (row == 2 ? 0.35f : 0f);
        float recoil = (row == 3) ? 12f : 0f;
        float drop = (row == 4) ? new[] { 0f, 10f, 24f, 36f }[col] : 0f;
        if (row == 4) wing = 36f;

        using (var outline = new Pen(Color.FromArgb(230, 18, 36, 48), 4f))
        using (var body = new SolidBrush(Color.FromArgb(255, 126, 196, 224)))
        using (var shade = new SolidBrush(Color.FromArgb(255, 46, 96, 122)))
        using (var belly = new SolidBrush(Color.FromArgb(255, 226, 244, 250)))
        using (var horn = new SolidBrush(Color.FromArgb(255, 232, 236, 240)))
        using (var eye = new SolidBrush(Color.FromArgb(255, 196, 42, 58)))
        {
            var state = g.Save();
            g.TranslateTransform(8f + recoil, bob + drop);

            PointF[] wingPoly =
            {
                new PointF(120f, 150f),
                new PointF(70f, 70f + wing),
                new PointF(150f, 36f + wing * 0.3f),
                new PointF(210f, 78f + wing * 0.2f),
                new PointF(188f, 150f),
            };
            g.FillPolygon(shade, wingPoly);
            g.DrawPolygon(outline, wingPoly);

            g.FillEllipse(shade, 78f, 132f, 150f, 86f);
            g.FillEllipse(body, 74f, 126f, 150f, 82f);
            g.FillEllipse(belly, 96f, 156f, 96f, 42f);
            g.DrawEllipse(outline, 74f, 126f, 150f, 82f);

            g.FillEllipse(shade, 196f, 150f, 46f, 28f);
            g.FillEllipse(body, 210f, 158f, 34f, 18f);

            g.FillEllipse(shade, 28f, 118f, 78f, 58f);
            g.FillEllipse(body, 18f, 108f, 84f, 62f);
            g.DrawEllipse(outline, 18f, 108f, 84f, 62f);
            PointF[] snout =
            {
                new PointF(20f, 132f),
                new PointF(4f, 146f + mouth * 8f),
                new PointF(36f, 162f + mouth * 10f),
                new PointF(48f, 140f),
            };
            g.FillPolygon(body, snout);
            g.DrawPolygon(outline, snout);
            if (mouth > 0.2f)
            {
                using (var maw = new SolidBrush(Color.FromArgb(240, 28, 48, 64)))
                    g.FillEllipse(maw, 10f, 142f, 24f, 8f + mouth * 10f);
            }

            PointF[] hornA = { new PointF(48f, 112f), new PointF(62f, 58f), new PointF(74f, 116f) };
            PointF[] hornB = { new PointF(70f, 116f), new PointF(96f, 46f), new PointF(104f, 120f) };
            g.FillPolygon(horn, hornA);
            g.FillPolygon(horn, hornB);
            g.DrawPolygon(outline, hornA);
            g.DrawPolygon(outline, hornB);
            g.FillEllipse(eye, 34f, 124f, 16f, 14f);
            using (var slit = new SolidBrush(Color.FromArgb(255, 28, 16, 20)))
                g.FillEllipse(slit, 40f, 126f, 5f, 10f);

            g.FillEllipse(shade, 24f, 168f, 28f, 18f);
            if (row == 2 && col == 2)
            {
                using (var claw = new Pen(horn.Color, 6f) { StartCap = LineCap.Round, EndCap = LineCap.Round })
                {
                    g.DrawLine(claw, 30f, 176f, 2f, 198f);
                    g.DrawLine(claw, 36f, 180f, 12f, 208f);
                    g.DrawLine(claw, 44f, 178f, 28f, 210f);
                }
            }

            using (var ice = new SolidBrush(Color.FromArgb(180, 210, 240, 255)))
            {
                PointF[] gem = { new PointF(150f, 118f), new PointF(166f, 146f), new PointF(134f, 146f) };
                g.FillPolygon(ice, gem);
            }
            g.Restore(state);
        }
    }

    struct Palette
    {
        public Color Body;
        public Color Shade;
        public Color Skin;
        public Color Trim;
        public static Palette For(string kind)
        {
            switch (kind)
            {
                case "shadow":
                    return new Palette
                    {
                        Body = Color.FromArgb(255, 54, 40, 84),
                        Shade = Color.FromArgb(255, 24, 16, 36),
                        Skin = Color.FromArgb(255, 228, 176, 154),
                        Trim = Color.FromArgb(255, 164, 110, 255),
                    };
                case "mystic":
                    return new Palette
                    {
                        Body = Color.FromArgb(255, 236, 244, 255),
                        Shade = Color.FromArgb(255, 118, 150, 196),
                        Skin = Color.FromArgb(255, 246, 210, 186),
                        Trim = Color.FromArgb(255, 90, 206, 255),
                    };
                case "skeleton":
                    return new Palette
                    {
                        Body = Color.FromArgb(255, 232, 224, 206),
                        Shade = Color.FromArgb(255, 128, 116, 102),
                        Skin = Color.FromArgb(255, 214, 206, 188),
                        Trim = Color.FromArgb(255, 176, 64, 58),
                    };
                case "cultist":
                    return new Palette
                    {
                        Body = Color.FromArgb(255, 92, 28, 48),
                        Shade = Color.FromArgb(255, 42, 12, 24),
                        Skin = Color.FromArgb(255, 196, 150, 132),
                        Trim = Color.FromArgb(255, 214, 176, 96),
                    };
                default:
                    return new Palette
                    {
                        Body = Color.FromArgb(255, 32, 150, 114),
                        Shade = Color.FromArgb(255, 16, 78, 62),
                        Skin = Color.FromArgb(255, 242, 196, 164),
                        Trim = Color.FromArgb(255, 230, 186, 84),
                    };
            }
        }
    }
}
