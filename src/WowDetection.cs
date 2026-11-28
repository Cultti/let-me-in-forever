using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
using System.Threading.Tasks;

public sealed class WowDetectionResult
{
    public bool Available;
    public string UnavailableReason;
    public bool InWorld;
    public string Screen = "Unknown";
    public bool PvpSelected, RpPvpSelected, RulesetConfirmEnabled;
    public bool HordeSelected, AllianceSelected, FactionSelectionAmbiguous, NamesVisible;
    public System.Drawing.Point RulesetButton, PvpCard, SelectButton;
    public System.Drawing.Point HordeRace, CustomizeButton, MainNameField, SecondaryNameField, FinishButton;
    public System.Drawing.Point RpPvpCard, AllianceRace, BackButton, CreateCharacterButton;
    public System.Drawing.Point ReconnectButton, OkayButton;
    public int FrameWidth, FrameHeight;
    public byte[] UnknownPng;
    public DateTime CapturedUtc;
    public string Details = "";
    public double ActionbarError;
    public double MinimapError;
}

public sealed class WowDiagnostics
{
    public static string AppVersion = "unknown";
    public static void SaveSettings(string path, string json)
    {
        string temporary = path + "." + Guid.NewGuid().ToString("N") + ".tmp";
        try
        {
            System.IO.File.WriteAllText(temporary, json, System.Text.Encoding.UTF8);
            if (System.IO.File.Exists(path)) System.IO.File.Replace(temporary, path, null);
            else System.IO.File.Move(temporary, path);
        }
        finally { if (System.IO.File.Exists(temporary)) System.IO.File.Delete(temporary); }
    }
    public readonly string SessionDirectory;
    private readonly object sync = new object();
    private bool inUnknown;
    private string lastImageHash;
    private DateTime lastImageAt = DateTime.MinValue;
    private int incidentCount;

    public WowDiagnostics(string root, string settingsJson)
    {
        SessionDirectory = System.IO.Path.Combine(root, "debug-" + Guid.NewGuid().ToString("N"));
        System.IO.Directory.CreateDirectory(SessionDirectory);
        // Never persist the supplied settings: they contain character names.
        Log("Session", "Let Me In Forever v" + AppVersion + "; technical logs and client screenshots");
    }

    public void Log(string kind, string message)
    {
        lock (sync)
            System.IO.File.AppendAllText(System.IO.Path.Combine(SessionDirectory, "session.log"), elapsed.ElapsedMilliseconds + "ms [" + kind + "] " + message + Environment.NewLine, System.Text.Encoding.UTF8);
    }

    public void ObserveKnown() { lock (sync) { inUnknown = false; } }
    private readonly System.Diagnostics.Stopwatch elapsed = System.Diagnostics.Stopwatch.StartNew();

    public string SaveUnknown(WowDetectionResult screen, string metadataJson)
    {
        if (screen.Screen != "Unknown") return null;
        return SaveReport(screen, metadataJson, "unknown", false);
    }

    public string SaveTimeout(WowDetectionResult screen, string metadataJson)
    {
        return SaveReport(screen, metadataJson, "timeout", true);
    }

    private string SaveReport(WowDetectionResult screen, string metadataJson, string kind, bool force)
    {
        if (!screen.Available || screen.UnknownPng == null || screen.UnknownPng.Length == 0) return null;
        lock (sync)
        {
            string hash;
            using (System.Security.Cryptography.SHA256 algorithm = System.Security.Cryptography.SHA256.Create())
                hash = Convert.ToBase64String(algorithm.ComputeHash(screen.UnknownPng));
            DateTime now = DateTime.UtcNow;
            // Save each encounter; for a persistent screen save changes at most once a minute.
            if (!force && inUnknown && (hash == lastImageHash || (now - lastImageAt).TotalSeconds < 60)) return null;
            string folder = System.IO.Path.Combine(SessionDirectory, kind + "-" + (++incidentCount).ToString("D4"));
            System.IO.Directory.CreateDirectory(folder);
            // Save the exact client frame for diagnosis; never persist caller settings/metadata.
            System.IO.File.WriteAllBytes(System.IO.Path.Combine(folder, "screen.png"), screen.UnknownPng);
            string safeMetadata = "{\"AppVersion\":\"" + AppVersion + "\",\"Reason\":\"" +
                (force ? "60-second loading timeout" : "Unrecognized screen") +
                "\",\"FrameWidth\":" + screen.FrameWidth + ",\"FrameHeight\":" + screen.FrameHeight + "}";
            System.IO.File.WriteAllText(System.IO.Path.Combine(folder, "details.json"), safeMetadata, System.Text.Encoding.UTF8);
            Log(kind == "unknown" ? "Unknown" : "Timeout", "Saved " + System.IO.Path.GetFileName(folder) + "; " + screen.Screen + "; " + screen.FrameWidth + "x" + screen.FrameHeight + "; " + screen.Details);
            System.IO.File.Copy(System.IO.Path.Combine(SessionDirectory, "session.log"), System.IO.Path.Combine(folder, "events-until-capture.log"));
            System.IO.File.WriteAllText(System.IO.Path.Combine(folder, "README.txt"), "screen.png is the exact game client frame captured for this unknown screen or timeout. It may show character names, account information or other private game content; review it before sharing. Text logs and metadata contain technical debug data, without configured names, settings, process identifiers, absolute paths or exception traces. events-until-capture.log contains technical session history. Export ZIP includes screenshots by default. Nothing is uploaded automatically.", System.Text.Encoding.UTF8);
            inUnknown = true;
            lastImageHash = hash;
            lastImageAt = now;
            return folder;
        }
    }
}

// Decisions are separate from input delivery so the whole recovery flow can be tested offline.
public sealed class WowAutomationDecision
{
    public string Action = "Wait";
    public string Message;
    public System.Drawing.Point Target;
}

public sealed class WowAutomation
{
    private string lastScreen = "";
    private int stableCount;
    private long nextActionAt;
    private int namePhase;
    private bool awaitingRace;
    private bool rulesetVerified, factionVerified;
    private bool recoveringConnection, timedOut;
    private bool localCreationRetry;
    private long waitingSince = -1;
    private readonly string ruleset, faction;
    private readonly Dictionary<string, int> attempts = new Dictionary<string, int>();

    public WowAutomation() : this("PvP", "Horde") { }
    public WowAutomation(string ruleset, string faction)
    {
        if (ruleset != "PvP" && ruleset != "RP PvP") throw new ArgumentException("Unsupported ruleset.");
        if (faction != "Horde" && faction != "Alliance") throw new ArgumentException("Unsupported faction.");
        this.ruleset = ruleset;
        this.faction = faction;
    }

    public void ForgetObservation() { lastScreen = ""; stableCount = 0; waitingSince = -1; }

    private void ResetForReconnect()
    {
        namePhase = 0;
        awaitingRace = rulesetVerified = factionVerified = false;
        localCreationRetry = false;
        nextActionAt = 0;
        attempts.Clear();
        recoveringConnection = true;
    }

    private WowAutomationDecision Wait(string message)
    {
        return new WowAutomationDecision { Message = message };
    }

    private WowAutomationDecision Act(string action, string message, System.Drawing.Point target, long now)
    {
        if (now < nextActionAt) return Wait("Waiting for the previous action...");
        int count;
        attempts.TryGetValue(action, out count);
        if (count >= 3) return Wait("Action did not complete. Check WoW, then Stop/Start.");
        attempts[action] = count + 1;
        nextActionAt = now + 1500;
        return new WowAutomationDecision { Action = action, Message = message, Target = target };
    }

    public WowAutomationDecision Update(WowDetectionResult screen, long now)
    {
        if (timedOut) return new WowAutomationDecision { Action = "StopTimeout", Message = "Stopped: no recognized screen within 60 seconds." };
        if (!screen.Available) { ForgetObservation(); return Wait(screen.UnavailableReason ?? "Paused: focus WoW to continue."); }
        if (lastScreen == screen.Screen) stableCount++;
        else { lastScreen = screen.Screen; stableCount = 1; }
        if (screen.Screen == "Unknown" || screen.Screen == "CharacterListLoading" || screen.Screen == "ModalWaiting")
        {
            if (waitingSince < 0) waitingSince = now;
            long elapsed = now - waitingSince;
            if (elapsed >= 60000)
            {
                timedOut = true;
                return new WowAutomationDecision { Action = "StopTimeout", Message = "Stopped: no recognized screen within 60 seconds. Diagnostics saved." };
            }
            int remaining = (int)Math.Ceiling((60000 - elapsed) / 1000.0);
            return Wait((screen.Screen == "Unknown" ? "Unrecognized screen" : "Loading/modal popup") + ": waiting (" + remaining + "s remaining).");
        }
        if (screen.Screen == "InWorld")
            return stableCount >= 3 ? new WowAutomationDecision { Action = "StopOnline", Message = "In-game UI detected. Stopped." } : Wait("In-game UI detected. Confirming...");
        if (stableCount < 2) return Wait("Confirming " + screen.Screen + "...");
        waitingSince = -1;
        if (screen.Screen == "Disconnected" || screen.Screen == "Reconnect")
        {
            if (!recoveringConnection) ResetForReconnect();
            System.Drawing.Point target = screen.Screen == "Disconnected" ? screen.OkayButton : screen.ReconnectButton;
            if (target.IsEmpty) return Wait("Waiting for the reconnect control...");
            return Act(screen.Screen == "Disconnected" ? "DismissDisconnect" : "Reconnect", screen.Screen == "Disconnected" ? "Disconnected: clicking Okay." : "Clicking Reconnect.", target, now);
        }
        recoveringConnection = false;
        if (screen.Screen == "FactionUnavailable")
        {
            if (screen.OkayButton.IsEmpty) return Wait("Waiting for the faction-error Okay button...");
            WowAutomationDecision decision = Act("DismissFactionUnavailable", "Faction unavailable: dismissing Okay; retrying here.", screen.OkayButton, now);
            if (decision.Action == "DismissFactionUnavailable") localCreationRetry = true;
            return decision;
        }
        if (screen.Screen == "CharacterSelection")
        {
            // Finish can return to the roster without entering the world. Never restart creation here.
            // This is a conservative terminal state, not proof of server acceptance or name matching.
            if (namePhase == 2)
                return stableCount >= 3 ? new WowAutomationDecision { Action = "StopAfterCreation", Message = "Returned to character selection after Finish. Check character." } : Wait("Character selection returned after Finish. Confirming...");
            if (namePhase != 0) { namePhase = 0; attempts.Clear(); }
            if (awaitingRace)
            {
                if (screen.CreateCharacterButton.IsEmpty) return Wait("Waiting for the Create Character button...");
                return Act("CreateCharacter", "Opening Create Character after ruleset selection.", screen.CreateCharacterButton, now);
            }
            rulesetVerified = factionVerified = false;
            return Act("OpenRuleset", "Recovery: opening Ruleset.", screen.RulesetButton, now);
        }
        if (screen.Screen == "Ruleset")
        {
            localCreationRetry = false;
            namePhase = 0;
            bool selected = ruleset == "PvP" ? screen.PvpSelected : screen.RpPvpSelected;
            if (!selected) return Act("ChooseRuleset", "Recovery: selecting " + ruleset + ".", ruleset == "PvP" ? screen.PvpCard : screen.RpPvpCard, now);
            if (!screen.RulesetConfirmEnabled || screen.SelectButton.IsEmpty)
                return Wait("Waiting for Select to become enabled...");
            WowAutomationDecision decision = Act("ConfirmRuleset", "Recovery: confirming " + ruleset + ".", screen.SelectButton, now);
            if (decision.Action == "ConfirmRuleset") { awaitingRace = true; rulesetVerified = true; }
            return decision;
        }
        if (screen.Screen == "RaceSelection")
        {
            localCreationRetry = false;
            awaitingRace = false;
            namePhase = 0;
            if (!rulesetVerified) return Act("BackToSelection", "Returning to selection to apply " + ruleset + ".", screen.BackButton, now);
            if (screen.FactionSelectionAmbiguous) return Wait("Waiting for an unambiguous faction selection...");
            bool selected = faction == "Horde" ? screen.HordeSelected : screen.AllianceSelected;
            if (!selected) return Act("ChooseFaction", "Recovery: selecting " + (faction == "Horde" ? "Undead (Horde)." : "Human (Alliance)."), faction == "Horde" ? screen.HordeRace : screen.AllianceRace, now);
            WowAutomationDecision decision = Act("Customize", "Recovery: opening Customize.", screen.CustomizeButton, now);
            if (decision.Action == "Customize") factionVerified = true;
            return decision;
        }
        if (screen.Screen == "Creation")
        {
            awaitingRace = false;
            attempts.Remove("DismissFactionUnavailable");
            if (!localCreationRetry && (!rulesetVerified || !factionVerified))
                return Act("BackToRace", "Returning to apply the selected ruleset and faction.", screen.BackButton, now);
            if (namePhase == 0)
            {
                WowAutomationDecision decision = Act("FillNames", "Entering the configured full name.", screen.MainNameField, now);
                if (decision.Action == "FillNames") namePhase = 1;
                return decision;
            }
            if (namePhase == 1)
            {
                if (!screen.NamesVisible)
                    return Act("FillNames", "Waiting for names to appear; retrying entry.", screen.MainNameField, now);
                WowAutomationDecision decision = Act("Finish", "Clicking Finish; preparing timed Enter presses.", screen.FinishButton, now);
                if (decision.Action == "Finish") namePhase = 2;
                return decision;
            }
            if (now < nextActionAt) return Wait("Waiting for Finish to complete...");
            if (localCreationRetry)
                return new WowAutomationDecision { Action = "AllowRetryFinish", Message = "Faction retry: staying here; waiting to click Finish." };
            return new WowAutomationDecision { Action = "AllowEnter", Message = "Creation screen ready. Waiting between Enter presses." };
        }
        return Wait("Paused: no action defined for this screen.");
    }
}

// Detect only fixed UI artwork, never the character, terrain, or nameplates.
public sealed class WowDetector
{
    // Analysis runs asynchronously and can exceed 1.5 seconds on native frames.
    // Keep a bounded age check, but never describe an expired result as lost focus.
    public const long MaximumObservationAgeMilliseconds = 5000;
    public static WowDetectionResult ValidateObservation(WowDetectionResult result, bool focused, long ageMilliseconds)
    {
        if (!focused) return new WowDetectionResult { UnavailableReason = "Paused: focus WoW to continue." };
        bool waiting = result.Screen == "Unknown" || result.Screen == "CharacterListLoading" || result.Screen == "ModalWaiting";
        if (result.Available && !waiting && (ageMilliseconds < 0 || ageMilliseconds > MaximumObservationAgeMilliseconds))
            return new WowDetectionResult { UnavailableReason = "Paused: screen check took too long; checking again." };
        return result;
    }
    [StructLayout(LayoutKind.Sequential)] private struct Rect { public int Left, Top, Right, Bottom; }
    [StructLayout(LayoutKind.Sequential)] private struct Point { public int X, Y; }
    [DllImport("user32.dll")] private static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] private static extern bool IsIconic(IntPtr window);
    [DllImport("user32.dll")] private static extern bool GetClientRect(IntPtr window, out Rect rect);
    [DllImport("user32.dll")] private static extern bool ClientToScreen(IntPtr window, ref Point point);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll", SetLastError = true)] private static extern bool PostMessage(IntPtr window, uint message, IntPtr key, IntPtr flags);
    [DllImport("user32.dll", EntryPoint = "PostMessageW", CharSet = CharSet.Unicode, SetLastError = true)] private static extern bool PostCharacter(IntPtr window, uint message, IntPtr key, IntPtr flags);
    public static bool CanInspect(IntPtr window) { return !IsIconic(window) && GetForegroundWindow() == window; }

    public static bool ClickTarget(IntPtr window, System.Drawing.Point point, int width, int height)
    {
        Rect rect;
        if (!CanInspect(window) || !GetClientRect(window, out rect) || rect.Right != width || rect.Bottom != height ||
            point.X <= 0 || point.Y <= 0 || point.X >= width || point.Y >= height) return false;
        IntPtr position = new IntPtr((point.Y << 16) | (point.X & 0xffff));
        return PostMessage(window, 0x200, IntPtr.Zero, position) &&
            PostMessage(window, 0x201, new IntPtr(1), position) && PostMessage(window, 0x202, IntPtr.Zero, position);
    }

    public static bool EnterName(IntPtr window, System.Drawing.Point point, int width, int height, string text)
    {
        if (String.IsNullOrWhiteSpace(text) || !ClickTarget(window, point, width, height)) return false;
        // Home + Delete clears a prior name without global modifiers or delayed WM_CHAR backspaces.
        if (!SendKey(window, 0x24)) return false;
        for (int i = 0; i < 64; i++)
            if (!SendKey(window, 0x2e)) return false;
        foreach (char c in text)
            if (!CanInspect(window) || !PostCharacter(window, 0x102, new IntPtr(c), new IntPtr(1))) return false;
        return true;
    }

    private static bool SendKey(IntPtr window, int key)
    {
        return CanInspect(window) && PostMessage(window, 0x100, new IntPtr(key), new IntPtr(1)) &&
            PostMessage(window, 0x101, new IntPtr(key), new IntPtr(unchecked((int)0xc0000001)));
    }

    private struct Sample { public int X, Y, R, G, B; }
    private sealed class Pattern { public int Width, Height; public Sample[] Samples; }
    private readonly List<Pattern> actionbar;
    private readonly List<Pattern> minimap;
    private readonly List<Pattern> creationName, creationSkin, selectionRuleset, selectionCreate;
    private readonly List<Pattern> rulesetTitle, rulesetPvp, rulesetRpPvp, rulesetSelected, rulesetSelect;
    private readonly List<Pattern> raceHorde, raceAlliance, factionHorde, factionAlliance, raceCustomize, raceSelected, backButton, retrievingCharacters;
    private readonly List<Pattern> reconnect, logout, createAccount, disconnectMessage, disconnectPrefix, factionUnavailable, okay, okayWord, dialogTopLeft, dialogBottomRight, dialogTopEdge;
    private sealed class Match
    {
        public double Error = 255;
        public int X, Y, Width, Height;
        public System.Drawing.Point Center { get { return new System.Drawing.Point(X + Width / 2, Y + Height / 2); } }
    }

    public WowDetector(string assetsDirectory)
    {
        actionbar = LoadPatterns(System.IO.Path.Combine(assetsDirectory, "actionbar.png"));
        minimap = LoadPatterns(System.IO.Path.Combine(assetsDirectory, "minimap.png"));
        creationName = LoadPatterns(System.IO.Path.Combine(assetsDirectory, "creation-name.png"), true);
        creationSkin = LoadPatterns(System.IO.Path.Combine(assetsDirectory, "creation-skin.png"), true);
        selectionRuleset = LoadPatterns(System.IO.Path.Combine(assetsDirectory, "selection-ruleset.png"), true);
        selectionCreate = LoadPatterns(System.IO.Path.Combine(assetsDirectory, "selection-create.png"), true);
        rulesetTitle = LoadPatterns(System.IO.Path.Combine(assetsDirectory, "ruleset-title.png"), true, false, false, true);
        rulesetPvp = LoadPatterns(System.IO.Path.Combine(assetsDirectory, "ruleset-pvp.png"), true, false, false, true);
        rulesetRpPvp = LoadPatterns(System.IO.Path.Combine(assetsDirectory, "ruleset-rppvp.png"), true, false, false, true);
        rulesetSelected = LoadPatterns(System.IO.Path.Combine(assetsDirectory, "ruleset-selected.png"), false, false, false, true);
        rulesetSelect = LoadPatterns(System.IO.Path.Combine(assetsDirectory, "ruleset-select.png"), true, false, false, true);
        raceHorde = LoadPatterns(System.IO.Path.Combine(assetsDirectory, "race-horde.png"), true);
        raceAlliance = LoadPatterns(System.IO.Path.Combine(assetsDirectory, "race-alliance.png"), true);
        factionHorde = LoadPatterns(System.IO.Path.Combine(assetsDirectory, "faction-horde.png"), true);
        factionAlliance = LoadPatterns(System.IO.Path.Combine(assetsDirectory, "faction-alliance.png"), true);
        raceCustomize = LoadPatterns(System.IO.Path.Combine(assetsDirectory, "race-customize.png"), true);
        raceSelected = LoadPatterns(System.IO.Path.Combine(assetsDirectory, "race-selected.png"));
        backButton = LoadPatterns(System.IO.Path.Combine(assetsDirectory, "back-button.png"), true);
        retrievingCharacters = LoadPatterns(System.IO.Path.Combine(assetsDirectory, "retrieving-characters.png"), false, true);
        reconnect = LoadPatterns(System.IO.Path.Combine(assetsDirectory, "login-reconnect.png"), false, true);
        logout = LoadPatterns(System.IO.Path.Combine(assetsDirectory, "login-logout.png"), true);
        createAccount = LoadPatterns(System.IO.Path.Combine(assetsDirectory, "login-create-account.png"), true);
        disconnectMessage = LoadPatterns(System.IO.Path.Combine(assetsDirectory, "disconnect-message.png"), false, true);
        disconnectPrefix = LoadPatterns(System.IO.Path.Combine(assetsDirectory, "disconnect-prefix.png"), false, true);
        factionUnavailable = LoadPatterns(System.IO.Path.Combine(assetsDirectory, "faction-unavailable.png"), false, true);
        okay = LoadPatterns(System.IO.Path.Combine(assetsDirectory, "disconnect-okay.png"), true);
        okayWord = LoadPatterns(System.IO.Path.Combine(assetsDirectory, "disconnect-okay.png"), false, true);
        dialogTopLeft = LoadPatterns(System.IO.Path.Combine(assetsDirectory, "dialog-top-left.png"), true, false, true);
        dialogBottomRight = LoadPatterns(System.IO.Path.Combine(assetsDirectory, "dialog-bottom-right.png"), true, false, true);
        dialogTopEdge = LoadPatterns(System.IO.Path.Combine(assetsDirectory, "dialog-top-edge.png"), true);
    }

    private static Bitmap Resize(Image image, int width, int height, bool transparent = false)
    {
        Bitmap output = new Bitmap(width, height, transparent ? PixelFormat.Format32bppArgb : PixelFormat.Format24bppRgb);
        using (Graphics g = Graphics.FromImage(output))
        {
            g.InterpolationMode = InterpolationMode.HighQualityBilinear;
            g.DrawImage(image, 0, 0, width, height);
        }
        return output;
    }

    private static List<Pattern> LoadPatterns(string path, bool allPixels = false, bool goldText = false, bool masked = false, bool wideScales = false)
    {
        List<Pattern> patterns = new List<Pattern>();
        using (Bitmap source = new Bitmap(path))
        {
            // UI size can vary somewhat independently of the window resolution.
            for (int step = 0; step <= (wideScales ? 24 : 12); step++)
            {
                double scale = (wideScales ? 0.25 : 0.35) + step * 0.025;
                using (Bitmap scaled = Resize(source, (int)Math.Round(source.Width * scale), (int)Math.Round(source.Height * scale), masked))
                {
                    List<Sample> samples = new List<Sample>();
                    for (int y = 0; y < scaled.Height; y++)
                    for (int x = 0; x < scaled.Width; x++)
                    {
                        Color c = scaled.GetPixel(x, y);
                        if (masked && c.A < 200) continue;
                        // Warm metal pixels are opaque UI. Ignore the background and black minimap.
                        if (goldText ? (c.R > 150 && c.G > 110 && c.B < c.G * 0.75) :
                            allPixels || (c.R > 45 && c.R > c.B * 1.35 && c.G > c.B * 1.1))
                            samples.Add(new Sample { X = x, Y = y, R = c.R, G = c.G, B = c.B });
                    }
                    // Very small text can lose its bright glyph pixels when downsampled.
                    // Skip that size rather than preventing the whole app from starting.
                    if (samples.Count < 25) continue;
                    // Spread the early rejection samples over the whole pattern.
                    Random random = new Random(42);
                    for (int i = samples.Count - 1; i > 0; i--)
                    {
                        int j = random.Next(i + 1);
                        Sample swap = samples[i]; samples[i] = samples[j]; samples[j] = swap;
                    }
                    if (samples.Count > 180) samples.RemoveRange(180, samples.Count - 180);
                    patterns.Add(new Pattern { Width = scaled.Width, Height = scaled.Height, Samples = samples.ToArray() });
                }
            }
        }
        if (patterns.Count == 0) throw new InvalidOperationException("UI reference has too few matching pixels: " + System.IO.Path.GetFileName(path));
        return patterns;
    }

    private static double Error(byte[] pixels, int stride, Pattern pattern, int x, int y, double limit)
    {
        double sum = 0;
        int count = 0;
        foreach (Sample s in pattern.Samples)
        {
            int offset = (y + s.Y) * stride + (x + s.X) * 3;
            sum += (Math.Abs(pixels[offset] - s.B) + Math.Abs(pixels[offset + 1] - s.G) + Math.Abs(pixels[offset + 2] - s.R)) / 3.0;
            count++;
            if (count >= 20 && sum / count > limit + 8) return 255;
        }
        return sum / count;
    }

    private static Match Find(byte[] pixels, int stride, List<Pattern> patterns, Rectangle region, bool dense = false, double searchLimit = 26)
    {
        // Clip every search to the current client frame, including narrow aspect ratios.
        region = Rectangle.Intersect(region, new Rectangle(0, 0, stride / 3, pixels.Length / stride));
        Match best = new Match();
        foreach (Pattern pattern in patterns)
        {
            int bestX = region.Left, bestY = region.Top;
            double coarseBest = 255;
            int searchStep = dense || pattern.Width > pattern.Height * 6 ? 1 : 2;
            for (int y = region.Top; y <= region.Bottom - pattern.Height; y += searchStep)
            for (int x = region.Left; x <= region.Right - pattern.Width; x += searchStep)
            {
                double error = Error(pixels, stride, pattern, x, y, searchLimit);
                if (error < coarseBest) { coarseBest = error; bestX = x; bestY = y; }
            }
            for (int y = Math.Max(region.Top, bestY - 2); y <= Math.Min(region.Bottom - pattern.Height, bestY + 2); y++)
            for (int x = Math.Max(region.Left, bestX - 2); x <= Math.Min(region.Right - pattern.Width, bestX + 2); x++)
            {
                double error = Error(pixels, stride, pattern, x, y, searchLimit);
                if (error < best.Error) best = new Match { Error = error, X = x, Y = y, Width = pattern.Width, Height = pattern.Height };
            }
        }
        return best;
    }

    public WowDetectionResult Analyze(Bitmap image)
    {
        int width = Math.Max(1, (int)Math.Round(image.Width * 720.0 / image.Height));
        using (Bitmap frame = Resize(image, width, 720))
        {
            BitmapData data = frame.LockBits(new Rectangle(0, 0, frame.Width, frame.Height), ImageLockMode.ReadOnly, PixelFormat.Format24bppRgb);
            byte[] pixels;
            int stride = data.Stride;
            try { pixels = new byte[stride * frame.Height]; Marshal.Copy(data.Scan0, pixels, 0, pixels.Length); }
            finally { frame.UnlockBits(data); }
            WowDetectionResult result = new WowDetectionResult { Available = true, FrameWidth = image.Width, FrameHeight = image.Height, CapturedUtc = DateTime.UtcNow };
            // Modal loading UI takes precedence over buttons still visible behind it.
            Match retrieving = Find(pixels, stride, retrievingCharacters, new Rectangle(width / 2 - 270, 270, 540, 180));
            result.Details = "retrieving=" + retrieving.Error.ToString("F1") + "; ";
            if (retrieving.Error < 19) { result.Screen = "CharacterListLoading"; return WithSnapshot(result, image); }
            // Creation context takes precedence over login lookalikes inside modal error text.
            Match name = Find(pixels, stride, creationName, new Rectangle(width / 2 - 240, 0, 480, 100));
            result.Details += "name=" + name.Error.ToString("F1") + "; ";
            bool onCreation = false;
            if (name.Error < 19)
            {
                Match skin = Find(pixels, stride, creationSkin, new Rectangle(width * 7 / 10, 65, width - width * 7 / 10, 180));
                result.Details += "skin=" + skin.Error.ToString("F1") + "; ";
                onCreation = skin.Error < 19;
            }
            if (onCreation)
            {
                PopulateCreation(result, name, pixels, stride, width, image);
                Match unavailable = Find(pixels, stride, factionUnavailable, new Rectangle(width / 2 - 250, 290, 500, 120));
                result.Details += "faction-unavailable=" + unavailable.Error.ToString("F1") + "; ";
                if (unavailable.Error < 19)
                {
                    Match confirm = Find(pixels, stride, okay, new Rectangle(width / 2 - 120, 330, 240, 110), true);
                    if (confirm.Error < 19)
                    {
                        result.Screen = "FactionUnavailable";
                        result.OkayButton = ToClient(confirm.Center, width, image);
                        return result;
                    }
                }
            }
            Match topLeft = Find(pixels, stride, dialogTopLeft, new Rectangle(width / 2 - 280, 230, 200, 180), true);
            result.Details += "dialog-tl=" + topLeft.Error.ToString("F1") + "; ";
            if (topLeft.Error < 19)
            {
                Match bottomRight = Find(pixels, stride, dialogBottomRight, new Rectangle(width / 2 + 80, 330, 200, 180), true);
                result.Details += "dialog-br=" + bottomRight.Error.ToString("F1") + "; dialog-at=" + topLeft.Center + "->" + bottomRight.Center + "; ";
                int dx = bottomRight.Center.X - topLeft.Center.X, dy = bottomRight.Center.Y - topLeft.Center.Y;
                Match edge = Find(pixels, stride, dialogTopEdge, new Rectangle(width / 2 - 45, Math.Max(0, topLeft.Y - 2), 90, 20), true);
                result.Details += "dialog-edge=" + edge.Error.ToString("F1") + "; ";
                // Border blending varies while a modal fades in/out. Keep the two corner,
                // center, size and scale checks, but allow this narrow edge-color variation.
                if (bottomRight.Error < 19 && edge.Error < 22 && dx >= 250 && dx <= 560 && dy >= 20 && dy <= 180 &&
                    Math.Abs((topLeft.Center.Y + bottomRight.Center.Y) / 2 - 360) <= 30 &&
                    Math.Abs(topLeft.Width - bottomRight.Width) <= 2)
                {
                    Match disconnected = Find(pixels, stride, disconnectMessage, new Rectangle(width / 2 - 260, 280, 520, 110));
                    Match prefix = Find(pixels, stride, disconnectPrefix, new Rectangle(width / 2 - 260, 280, 520, 110));
                    Match confirm = Find(pixels, stride, okay, new Rectangle(width / 2 - 120, 330, 240, 110), true);
                    result.Details += "disconnect=" + disconnected.Error.ToString("F1") + "; disconnect-prefix=" + prefix.Error.ToString("F1") + "; okay=" + confirm.Error.ToString("F1") + "; ";
                    if ((disconnected.Error < 19 || prefix.Error < 19) && confirm.Error < 19)
                    {
                        // Match the Okay letters at this button, not just a similar red background.
                        // The second layout has Help on the left and Okay on the right.
                        List<Pattern> sizes = new List<Pattern>();
                        foreach (Pattern pattern in okayWord)
                            if (Math.Abs(pattern.Width - confirm.Width) <= 1 && Math.Abs(pattern.Height - confirm.Height) <= 1) sizes.Add(pattern);
                        Match word = Find(pixels, stride, sizes, new Rectangle(confirm.X - 2, confirm.Y - 2, confirm.Width + 4, confirm.Height + 4), true);
                        result.Details += "okay-word=" + word.Error.ToString("F1") + "; ";
                        if (word.Error < 30)
                        {
                            result.Screen = "Disconnected";
                            result.OkayButton = ToClient(confirm.Center, width, image);
                            return result;
                        }
                    }
                    // Unknown modal content blocks all buttons and Enter on the screen behind it.
                    result.Screen = "ModalWaiting";
                    return WithSnapshot(result, image);
                }
            }
            if (onCreation) { result.Screen = "Creation"; return result; }
            Match reconnectMatch = Find(pixels, stride, reconnect, new Rectangle(width / 2 - 120, 290, 240, 120), true);
            if (reconnectMatch.Error < 19)
            {
                Match logoutMatch = Find(pixels, stride, logout, new Rectangle(width / 2 - 90, 380, 180, 90), true);
                Match accountMatch = Find(pixels, stride, createAccount, new Rectangle(width - 160, 610, 160, 80), true);
                double scale = reconnectMatch.Width / 146.0;
                bool aligned = Math.Abs(reconnectMatch.Center.X - width / 2) < Math.Max(5, 20 * scale) &&
                    Math.Abs(logoutMatch.Center.X - reconnectMatch.Center.X) < Math.Max(5, 20 * scale) &&
                    Math.Abs(logoutMatch.Center.Y - reconnectMatch.Center.Y - 121 * scale) < 12;
                result.Details += "reconnect=" + reconnectMatch.Error.ToString("F1") + "; logout=" + logoutMatch.Error.ToString("F1") +
                    "; create-account=" + accountMatch.Error.ToString("F1") + "; login-aligned=" + aligned + "; ";
                if (logoutMatch.Error < 19 && accountMatch.Error < 19 && aligned)
                {
                    result.Screen = "Reconnect";
                    result.ReconnectButton = ToClient(reconnectMatch.Center, width, image);
                    return result;
                }
            }
            Match ruleset = Find(pixels, stride, selectionRuleset, new Rectangle(width / 2 - 130, 0, 330, 90));
            result.Details += "; ruleset=" + ruleset.Error.ToString("F1");
            if (ruleset.Error < 18)
            {
                Match create = Find(pixels, stride, selectionCreate, new Rectangle(width * 7 / 10, 570, width - width * 7 / 10, 150));
                result.Details += "; create=" + create.Error.ToString("F1");
                if (create.Error < 18)
                {
                    result.Screen = "CharacterSelection";
                    result.RulesetButton = ToClient(ruleset.Center, width, image);
                    result.CreateCharacterButton = ToClient(create.Center, width, image);
                    return result;
                }
            }
            Match title = Find(pixels, stride, rulesetTitle, new Rectangle(Math.Max(0, width / 2 - 380), 100, Math.Min(760, width), 120), true, 40);
            result.Details += "; title=" + title.Error.ToString("F1");
            // Native font rasterization varies. The title is a coarse cue; two unique
            // card icons must still match strictly and agree on layout and scale.
            if (title.Error < 40)
            {
                Match pvp = Find(pixels, stride, rulesetPvp, new Rectangle(width / 2 - 250, 230, 300, 190));
                Match rp = Find(pixels, stride, rulesetRpPvp, new Rectangle(width / 2 + 120, 230, Math.Min(300, width / 2 - 120), 190));
                Match select = Find(pixels, stride, rulesetSelect, new Rectangle(width * 7 / 10, 620, width - width * 7 / 10, 100));
                result.Details += "; pvp=" + pvp.Error.ToString("F1") + "; rp-pvp=" + rp.Error.ToString("F1") + "; select=" + select.Error.ToString("F1");
                // The initial picker has no selected card and a disabled Select button.
                // Its title and both unique card icons identify the screen independently.
                double cardScale = (pvp.Width + rp.Width) / 156.0;
                bool cardsAligned = Math.Abs(pvp.Width - rp.Width) <= 2 &&
                    Math.Abs(pvp.Center.Y - rp.Center.Y) <= Math.Max(3, 8 * cardScale) &&
                    Math.Abs(rp.Center.X - pvp.Center.X - 680 * cardScale) <= Math.Max(12, 40 * cardScale);
                if (pvp.Error < 19 && rp.Error < 19 && cardsAligned)
                {
                    result.Screen = "Ruleset";
                    result.PvpCard = ToClient(pvp.Center, width, image);
                    result.RpPvpCard = ToClient(rp.Center, width, image);
                    result.RulesetConfirmEnabled = select.Error < 19;
                    if (result.RulesetConfirmEnabled) result.SelectButton = ToClient(select.Center, width, image);
                    Match selected = SelectedRuleset(pixels, stride, pvp);
                    result.PvpSelected = selected.Error < 19;
                    result.Details += "; selected=" + selected.Error.ToString("F1");
                    Match rpSelected = SelectedRuleset(pixels, stride, rp);
                    result.RpPvpSelected = rpSelected.Error < 19;
                    result.Details += "; rp-selected=" + rpSelected.Error.ToString("F1");
                    return result;
                }
            }
            Match horde = Find(pixels, stride, raceHorde, new Rectangle(0, 0, width / 3, 180));
            if (horde.Error < 18)
            {
                Match alliance = Find(pixels, stride, raceAlliance, new Rectangle(0, 0, width / 3, 180));
                Match customize = Find(pixels, stride, raceCustomize, new Rectangle(width * 7 / 10, 620, width - width * 7 / 10, 100));
                result.Details += "; horde-banner=" + horde.Error.ToString("F1") + "; alliance-banner=" + alliance.Error.ToString("F1") + "; customize=" + customize.Error.ToString("F1");
                if (alliance.Error < 19 && customize.Error < 19)
                {
                    result.Screen = "RaceSelection";
                    // Portrait artwork changes with gender and model settings. Locate target
                    // slots from the fixed faction banners, and verify the selected gold frame.
                    double hordeScale = horde.Width / 87.0, allianceScale = alliance.Width / 114.0;
                    result.HordeRace = ToClient(BannerOffset(horde, hordeScale, -2, 190), width, image);
                    result.AllianceRace = ToClient(BannerOffset(alliance, allianceScale, -2, 70), width, image);
                    result.CustomizeButton = ToClient(customize.Center, width, image);
                    Match back = Find(pixels, stride, backButton, new Rectangle(0, 620, width / 3, 100));
                    if (back.Error < 19) result.BackButton = ToClient(back.Center, width, image);
                    double hordeFrame = SelectedFaction(pixels, stride, horde, hordeScale);
                    double allianceFrame = SelectedFaction(pixels, stride, alliance, allianceScale);
                    double scale = (hordeScale + allianceScale) / 2;
                    Rectangle headerRegion = new Rectangle(width - (int)(430 * scale), (int)(75 * scale), (int)(300 * scale), (int)(50 * scale));
                    Match hordeHeader = Find(pixels, stride, factionHorde, headerRegion, true);
                    Match allianceHeader = Find(pixels, stride, factionAlliance, headerRegion, true);
                    // Native font rasterization differs from resizing a 1440p screenshot.
                    // A unique selected gold frame identifies its faction without a text match.
                    bool hordeGold = hordeFrame < 19, allianceGold = allianceFrame < 19;
                    result.HordeSelected = hordeGold && (!allianceGold || (hordeHeader.Error < 19 && hordeHeader.Error + 4 < allianceHeader.Error));
                    result.AllianceSelected = allianceGold && (!hordeGold || (allianceHeader.Error < 19 && allianceHeader.Error + 4 < hordeHeader.Error));
                    result.FactionSelectionAmbiguous = hordeGold && allianceGold && !result.HordeSelected && !result.AllianceSelected;
                    result.Details += "; horde-frame=" + hordeFrame.ToString("F1") + "; horde-header=" + hordeHeader.Error.ToString("F1") +
                        "; alliance-frame=" + allianceFrame.ToString("F1") + "; alliance-header=" + allianceHeader.Error.ToString("F1");
                    return result;
                }
            }
            Match bar = Find(pixels, stride, actionbar, new Rectangle(20, 510, width * 3 / 5, 210));
            Match map = Find(pixels, stride, minimap, new Rectangle(width * 7 / 10, 0, width - width * 7 / 10, 270));
            result.InWorld = bar.Error < 19 && map.Error < 19;
            result.ActionbarError = bar.Error;
            result.MinimapError = map.Error;
            if (result.InWorld) result.Screen = "InWorld";
            if (result.Screen == "Unknown") return WithSnapshot(result, image);
            return result;
        }
    }

    private static System.Drawing.Point BannerOffset(Match banner, double scale, double x, double y)
    {
        return new System.Drawing.Point(banner.Center.X + (int)Math.Round(x * scale), banner.Center.Y + (int)Math.Round(y * scale));
    }

    private double SelectedFaction(byte[] pixels, int stride, Match banner, double scale)
    {
        double best = 255;
        for (int row = 0; row < 4; row++)
        {
            System.Drawing.Point topLeft = BannerOffset(banner, scale, -37, 35 + row * 116);
            Match slot = new Match { X = topLeft.X, Y = topLeft.Y, Width = (int)Math.Round(70 * scale), Height = (int)Math.Round(74 * scale) };
            best = Math.Min(best, SelectedRace(pixels, stride, slot).Error);
        }
        return best;
    }

    private static WowDetectionResult WithSnapshot(WowDetectionResult result, Bitmap image)
    {
        using (System.IO.MemoryStream png = new System.IO.MemoryStream())
        { image.Save(png, ImageFormat.Png); result.UnknownPng = png.ToArray(); }
        return result;
    }

    private void PopulateCreation(WowDetectionResult result, Match name, byte[] pixels, int stride, int width, Bitmap image)
    {
        Match back = Find(pixels, stride, backButton, new Rectangle(0, 620, width / 3, 100));
        if (back.Error < 19) result.BackButton = ToClient(back.Center, width, image);
        double scale = name.Width / 116.0;
        System.Drawing.Point main = new System.Drawing.Point(name.Center.X - (int)(203 * scale), name.Center.Y + (int)(35 * scale));
        System.Drawing.Point secondary = new System.Drawing.Point(name.Center.X + (int)(204 * scale), name.Center.Y + (int)(35 * scale));
        result.MainNameField = ToClient(main, width, image);
        result.SecondaryNameField = ToClient(secondary, width, image);
        result.FinishButton = ToClient(new System.Drawing.Point(width - (int)(205 * scale), 720 - (int)(72 * scale)), width, image);
        result.NamesVisible = HasName(pixels, stride, width, main, scale) && HasName(pixels, stride, width, secondary, scale);
    }

    private Match SelectedRuleset(byte[] pixels, int stride, Match icon)
    {
        double scale = icon.Width / 78.0;
        int x = (int)Math.Round(icon.X - 90 * scale), y = (int)Math.Round(icon.Y - 92 * scale);
        return Find(pixels, stride, rulesetSelected, new Rectangle(Math.Max(0, x - 7), Math.Max(0, y - 7), (int)(40 * scale) + 16, (int)(48 * scale) + 16), true);
    }

    private Match SelectedRace(byte[] pixels, int stride, Match portrait)
    {
        double scale = portrait.Width / 70.0;
        int x = (int)Math.Round(portrait.X - 17 * scale), y = (int)Math.Round(portrait.Y - 18 * scale);
        return Find(pixels, stride, raceSelected, new Rectangle(Math.Max(0, x - 4), Math.Max(0, y - 4), (int)(25 * scale) + 10, (int)(25 * scale) + 10), true);
    }

    private static bool HasName(byte[] pixels, int stride, int width, System.Drawing.Point center, double scale)
    {
        int count = 0;
        int halfWidth = (int)(170 * scale), halfHeight = Math.Max(3, (int)(13 * scale));
        for (int y = Math.Max(0, center.Y - halfHeight); y < Math.Min(720, center.Y + halfHeight); y++)
        for (int x = Math.Max(0, center.X - halfWidth); x < Math.Min(width, center.X + halfWidth); x++)
        {
            int offset = y * stride + x * 3;
            if (pixels[offset + 2] > 170 && pixels[offset + 1] > 140 && pixels[offset] > 80) count++;
        }
        return count >= 12;
    }

    private static System.Drawing.Point ToClient(System.Drawing.Point point, int normalizedWidth, Bitmap source)
    {
        return new System.Drawing.Point((int)Math.Round(point.X * (double)source.Width / normalizedWidth), (int)Math.Round(point.Y * (double)source.Height / 720));
    }

    public Task<WowDetectionResult> CheckAsync(IntPtr window)
    {
        return Task.Run(() => CaptureAndAnalyze(window));
    }

    private WowDetectionResult CaptureAndAnalyze(IntPtr window)
    {
        Rect rect;
        Point origin = new Point();
        if (IsIconic(window) || GetForegroundWindow() != window || !GetClientRect(window, out rect) || !ClientToScreen(window, ref origin))
            return new WowDetectionResult();
        int width = rect.Right - rect.Left, height = rect.Bottom - rect.Top;
        if (width < 640 || height < 360) return new WowDetectionResult();
        using (Bitmap frame = new Bitmap(width, height, PixelFormat.Format24bppRgb))
        {
            using (Graphics g = Graphics.FromImage(frame))
                g.CopyFromScreen(origin.X, origin.Y, 0, 0, new Size(width, height), CopyPixelOperation.SourceCopy);
            if (GetForegroundWindow() != window) return new WowDetectionResult();
            return Analyze(frame);
        }
    }
}
