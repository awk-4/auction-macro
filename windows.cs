// Auction Macro for Windows: the window and the macro in one file.
//
// Same behaviour as the Mac app (ui.swift + main.swift, blind mode): it repeats "click the item, type the starting
// price, type the buy now price (or click NO BUY NOW), pick how long, press the big button twice" until Backspace.
// It takes no screenshots and reads nothing. It only clicks while Roblox is the window in front.
//
// Positions were measured on the Mac, Roblox full screen at 1920 x 1080, and are stretched to the real screen size.
// NOT tested on Windows (written 2026-12-11 on a Mac): it assumes the game draws its window the same there.
//
// Written in old C# (version 5) on purpose, so the compiler that ships with every Windows can build it:
//   C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe /target:winexe /win32icon:windows.ico
//       "/out:Auction Macro.exe" /r:System.Windows.Forms.dll /r:System.Drawing.dll windows.cs

using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

[StructLayout(LayoutKind.Sequential)]
struct POINT { public int X, Y; }

[StructLayout(LayoutKind.Sequential)]
struct MOUSEINPUT { public int dx, dy; public uint mouseData, dwFlags, time; public IntPtr dwExtraInfo; }

[StructLayout(LayoutKind.Sequential)]
struct KEYBDINPUT { public ushort wVk, wScan; public uint dwFlags, time; public IntPtr dwExtraInfo; }

[StructLayout(LayoutKind.Explicit)]
struct InputUnion
{
    [FieldOffset(0)] public MOUSEINPUT mi;
    [FieldOffset(0)] public KEYBDINPUT ki;
}

[StructLayout(LayoutKind.Sequential)]
struct INPUT { public uint type; public InputUnion u; }

[StructLayout(LayoutKind.Sequential)]
struct KBDLLHOOKSTRUCT { public uint vkCode, scanCode, flags, time; public IntPtr dwExtraInfo; }

delegate IntPtr HookProc(int code, IntPtr wParam, IntPtr lParam);

static class Native
{
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern int GetSystemMetrics(int n);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr window, out uint processId);
    [DllImport("user32.dll")] public static extern IntPtr GetKeyboardLayout(uint thread);
    [DllImport("user32.dll")] public static extern uint MapVirtualKeyEx(uint code, uint mapType, IntPtr layout);
    [DllImport("user32.dll")] public static extern short GetAsyncKeyState(int vk);
    [DllImport("user32.dll")] public static extern bool GetCursorPos(out POINT p);
    [DllImport("user32.dll")] public static extern uint SendInput(uint count, INPUT[] inputs, int size);
    [DllImport("user32.dll")] public static extern IntPtr SetWindowsHookEx(int id, HookProc fn, IntPtr module, uint thread);
    [DllImport("user32.dll")] public static extern IntPtr CallNextHookEx(IntPtr hook, int code, IntPtr wParam, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr window);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr GetModuleHandle(string name);
    [DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr window, int what, ref int value, int size);

    // Is the Roblox game (not Studio) the window in front?
    public static bool RobloxInFront()
    {
        try
        {
            uint pid;
            GetWindowThreadProcessId(GetForegroundWindow(), out pid);
            if (pid == 0) return false;
            string name = Process.GetProcessById((int)pid).ProcessName.ToLowerInvariant();
            if (name.Contains("studio")) return false;
            return name.Contains("roblox") || name == "windows10universal";   // the second is the Microsoft Store Roblox
        }
        catch { return false; }
    }
}

// ---------- the macro ----------
static class Macro
{
    public static volatile bool StopAsked;
    public static readonly IntPtr OwnTag = new IntPtr(0xA11C);   // marks key presses made by this tool

    class Stopped : Exception { }
    class LeftRoblox : Exception { }

    static Random rng = new Random();
    static double scaleX = 1, scaleY = 1;
    static int screenW = 1920, screenH = 1080;

    static double Rnd(double a, double b) { return a + rng.NextDouble() * (b - a); }

    // short exact wait (Windows sleeps are only exact to about 15 ms)
    static void Nap(double seconds)
    {
        Stopwatch w = Stopwatch.StartNew();
        while (w.Elapsed.TotalSeconds < seconds) { }
    }

    // longer wait that ends at once when Backspace is pressed
    static void Pause(double seconds)
    {
        Stopwatch w = Stopwatch.StartNew();
        while (true)
        {
            if (StopAsked) throw new Stopped();
            double left = seconds - w.Elapsed.TotalSeconds;
            if (left <= 0) break;
            if (left > 0.04) Thread.Sleep(10);
        }
    }

    static void Guard()
    {
        if (StopAsked) throw new Stopped();
        if (!Native.RobloxInFront()) throw new LeftRoblox();
    }

    static void Mouse(uint flags, double x, double y)
    {
        INPUT[] one = new INPUT[1];
        one[0].type = 0;
        one[0].u.mi.dx = (int)Math.Round(x * 65535.0 / Math.Max(1, screenW - 1));
        one[0].u.mi.dy = (int)Math.Round(y * 65535.0 / Math.Max(1, screenH - 1));
        one[0].u.mi.dwFlags = flags | 0x8000;        // absolute position
        Native.SendInput(1, one, Marshal.SizeOf(typeof(INPUT)));
    }
    const uint MOVE = 0x0001, DOWN = 0x0002, UP = 0x0004;

    static void MoveTo(double tx, double ty)
    {
        Guard();
        POINT from;
        Native.GetCursorPos(out from);
        int steps = rng.Next(2, 4);
        for (int i = 1; i <= steps; i++)
        {
            double t = (double)i / steps;
            double ease = t * t * (3 - 2 * t);
            Mouse(MOVE, from.X + (tx - from.X) * ease, from.Y + (ty - from.Y) * ease);
            Nap(Rnd(0.004, 0.007));
        }
        Mouse(MOVE, tx, ty);
        Pause(Rnd(0.02, 0.03));
    }

    static void Click(double px, double py, double spread)
    {
        double s = spread * Math.Min(scaleX, scaleY);
        double x = px * scaleX + Rnd(-s, s), y = py * scaleY + Rnd(-s, s);
        MoveTo(x, y);
        Guard();
        Mouse(DOWN, x, y);
        Nap(Rnd(0.015, 0.025));
        Mouse(UP, x, y);
        Pause(Rnd(0.04, 0.06));
    }

    // Double click a text box: the game selects all the text in it, so typing replaces it.
    static void DoubleClick(double px, double py, double spread)
    {
        double s = spread * Math.Min(scaleX, scaleY);
        double x = px * scaleX + Rnd(-s, s), y = py * scaleY + Rnd(-s, s);
        MoveTo(x, y);
        for (int n = 0; n < 2; n++)
        {
            Guard();
            Mouse(DOWN, x, y);
            Nap(Rnd(0.018, 0.024));
            Mouse(UP, x, y);
            Nap(Rnd(0.048, 0.069));
        }
        Pause(Rnd(0.05, 0.07));
    }

    static void Key(ushort vk)
    {
        Guard();
        ushort scan = (ushort)Native.MapVirtualKeyEx(vk, 0, IntPtr.Zero);
        for (int i = 0; i < 2; i++)
        {
            INPUT[] one = new INPUT[1];
            one[0].type = 1;
            one[0].u.ki.wVk = vk;
            one[0].u.ki.wScan = scan;
            one[0].u.ki.dwFlags = i == 0 ? 0u : 0x0002u;   // down, then up
            one[0].u.ki.dwExtraInfo = OwnTag;
            Native.SendInput(1, one, Marshal.SizeOf(typeof(INPUT)));
            Nap(Rnd(0.018, 0.024));      // held longer than one game frame, or the game misses the key
        }
    }

    static void TypeNumber(string digits)
    {
        foreach (char c in digits) if (c >= '0' && c <= '9') Key((ushort)c);
        Pause(Rnd(0.03, 0.05));
    }

    // Waits until Roblox is the window in front. false = it never was within a minute.
    static bool WaitForRoblox()
    {
        Stopwatch w = Stopwatch.StartNew();
        while (!Native.RobloxInFront())
        {
            if (w.Elapsed.TotalSeconds > 60) return false;
            Pause(0.25);
        }
        Pause(0.8);
        return true;
    }

    // One try. Positions are for 1920 x 1080 (see the top of the file).
    static void OneTry(int slot, string start, string buy, int minutes)
    {
        int column = (slot - 1) % 6, row = (slot - 1) / 6;
        Click(267 + 138 * column, 338 + (int)(138.5 * row), 14);
        DoubleClick(1250, 522, 18);
        TypeNumber(start);
        if (buy.Length > 0)
        {
            DoubleClick(1250, 600, 18);
            TypeNumber(buy);
        }
        else
        {
            Click(1530, 600, 10);        // NO BUY NOW. This position is a guess, not checked in the game.
        }
        double durationX = minutes == 15 ? 1295 : minutes == 30 ? 1385 : minutes == 60 ? 1475 : 1565;
        Click(durationX, 663, 10);       // also leaves the text box, which is what sets the price
        Click(1396, 919, 30);            // the big button, then again
        Pause(Rnd(0.12, 0.16));
        Guard();
        POINT at;
        Native.GetCursorPos(out at);
        Mouse(DOWN, at.X, at.Y);
        Nap(Rnd(0.015, 0.025));
        Mouse(UP, at.X, at.Y);
        Pause(1.5);                      // the game answers and clears the form
    }

    // Every 15 minutes: close the Auction House and open it again on the Sell tab (the game's servers reset sometimes).
    static void Reopen()
    {
        Click(1727, 88, 8);   Pause(Rnd(1.0, 1.3));    // red X
        Click(74, 778, 12);   Pause(Rnd(1.0, 1.3));    // MORE
        Click(789, 707, 25);  Pause(Rnd(1.2, 1.5));    // AUCTION HOUSE
        Click(504, 189, 15);  Pause(Rnd(1.0, 1.3));    // SELL tab
    }

    public static void Run(int slot, string start, string buy, int minutes)
    {
        screenW = Native.GetSystemMetrics(0);
        screenH = Native.GetSystemMetrics(1);
        scaleX = screenW / 1920.0;
        scaleY = screenH / 1080.0;
        try
        {
            if (!WaitForRoblox()) return;
            Stopwatch began = Stopwatch.StartNew();
            int tries = 0;
            Stopwatch sinceReopen = Stopwatch.StartNew();
            while (true)    // no limit: it runs until Backspace
            {
                try
                {
                    if (sinceReopen.Elapsed.TotalMinutes >= 15) { Reopen(); sinceReopen.Restart(); }
                    OneTry(slot, start, buy, minutes);
                    tries++;
                }
                catch (LeftRoblox)
                {
                    if (!WaitForRoblox()) return;    // another window is in front: wait for Roblox to come back
                    continue;
                }
                Pause(Rnd(0.03, 0.08));
            }
        }
        catch (Stopped) { }
    }
}

// ---------- the window ----------
// Always dark, with the colours of the Mac window.
static class Dark
{
    public static readonly Color Back = Color.FromArgb(41, 41, 40), Box = Color.FromArgb(54, 55, 51);
    public static readonly Color Words = Color.FromArgb(223, 223, 222), Dim = Color.FromArgb(160, 160, 158);
}

// Windows draws its own buttons light, so this one draws itself.
class DarkButton : Button
{
    bool over = false, down = false;
    public DarkButton() { SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer, true); }
    protected override void OnMouseEnter(EventArgs e) { over = true; Invalidate(); base.OnMouseEnter(e); }
    protected override void OnMouseLeave(EventArgs e) { over = false; Invalidate(); base.OnMouseLeave(e); }
    protected override void OnMouseDown(MouseEventArgs e) { down = true; Invalidate(); base.OnMouseDown(e); }
    protected override void OnMouseUp(MouseEventArgs e) { down = false; Invalidate(); base.OnMouseUp(e); }
    protected override void OnEnabledChanged(EventArgs e) { over = down = false; Invalidate(); base.OnEnabledChanged(e); }
    protected override void OnPaint(PaintEventArgs e)
    {
        int shade = !Enabled ? 62 : down ? 80 : over ? 116 : 100;
        e.Graphics.Clear(Color.FromArgb(shade, shade, shade));
        if (Focused && ShowFocusCues)
            using (Pen p = new Pen(Dark.Words)) e.Graphics.DrawRectangle(p, 1, 1, Width - 3, Height - 3);
        TextRenderer.DrawText(e.Graphics, Text, Font, ClientRectangle, Enabled ? Color.White : Color.FromArgb(125, 125, 125),
            TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine);
    }
}

class MainForm : Form
{
    TextBox slotBox, startBox, buyBox, minutesBox;
    Button onButton, offButton, startButton, stopButton;
    NotifyIcon tray;
    System.Windows.Forms.Timer timer;
    bool isOn = true, started = false, loading = true, reallyQuit = false;
    Thread worker;
    bool quoteDown = false;

    static HookProc hookProc;       // kept so it is not cleaned up while Windows still calls it
    static IntPtr hook = IntPtr.Zero;
    static MainForm theForm;

    static string SettingsPath()
    {
        string folder = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "AuctionMacro");
        Directory.CreateDirectory(folder);
        return Path.Combine(folder, "settings.txt");
    }

    TextBox AddRow(string label, int y, string value)
    {
        Label l = new Label();
        l.Text = label;
        l.Location = new Point(20, y + 3);
        l.AutoSize = true;
        Controls.Add(l);
        TextBox box = new TextBox();
        box.Location = new Point(150, y);
        box.Width = 140;
        box.Text = value;
        box.MaxLength = 12;
        box.BackColor = Dark.Box;
        box.ForeColor = Dark.Words;
        box.BorderStyle = BorderStyle.FixedSingle;
        box.KeyPress += delegate(object s, KeyPressEventArgs e)
        {
            if (!char.IsControl(e.KeyChar) && !char.IsDigit(e.KeyChar)) e.Handled = true;   // digits only
        };
        box.TextChanged += delegate { Save(); };
        Controls.Add(box);
        return box;
    }

    Button AddButton(string text, int x, int y, EventHandler click)
    {
        Button b = new DarkButton();
        b.Text = text;
        b.Location = new Point(x, y);
        b.Size = new Size(90, 30);
        b.Click += click;
        Controls.Add(b);
        return b;
    }

    public MainForm()
    {
        theForm = this;
        Text = "Auction Macro";
        BackColor = Dark.Back;
        ForeColor = Dark.Words;
        Font = SystemFonts.MessageBoxFont;
        AutoScaleDimensions = new SizeF(96F, 96F);
        AutoScaleMode = AutoScaleMode.Dpi;
        ClientSize = new Size(465, 270);
        FormBorderStyle = FormBorderStyle.FixedSingle;
        MaximizeBox = false;
        StartPosition = FormStartPosition.CenterScreen;
        try { Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath); } catch { }

        string slot = "1", start = "", buy = "", minutes = "15";
        try
        {
            foreach (string line in File.ReadAllLines(SettingsPath()))
            {
                int i = line.IndexOf('=');
                if (i < 1) continue;
                string k = line.Substring(0, i).Trim(), v = line.Substring(i + 1).Trim();
                if (k == "slot") slot = v;
                else if (k == "start") start = v;
                else if (k == "buy") buy = v;
                else if (k == "minutes") minutes = v;
                else if (k == "on") isOn = v != "0";
            }
        }
        catch { }

        slotBox = AddRow("Slot", 20, slot);
        startBox = AddRow("Starting price", 55, start);
        buyBox = AddRow("Buy now price", 90, buy);
        minutesBox = AddRow("Minutes", 125, minutes);
        Label hint = new Label();
        hint.Text = "0 = no buy now";
        hint.ForeColor = Dark.Dim;
        hint.AutoSize = true;
        hint.Location = new Point(300, 93);
        Controls.Add(hint);

        onButton = AddButton("On", 20, 165, delegate { isOn = true; Save(); RefreshButtons(); });
        offButton = AddButton("Off", 115, 165, delegate { isOn = false; Save(); RefreshButtons(); });
        startButton = AddButton("Start", 230, 165, delegate { StartMacro(); });
        stopButton = AddButton("Stop", 325, 165, delegate { StopMacro(); });

        Label help = new Label();
        help.Text = "In Roblox, open the Auction House Sell tab, press ' or Start to start, Backspace or Stop to stop.";
        help.ForeColor = Dark.Dim;
        help.Location = new Point(20, 210);
        help.Size = new Size(425, 50);
        Controls.Add(help);

        tray = new NotifyIcon();
        tray.Icon = Icon;
        tray.Text = "Auction Macro";
        tray.Visible = false;
        tray.Click += delegate { ShowWindow(); };
        ContextMenuStrip menu = new ContextMenuStrip();
        menu.Items.Add("Open", null, delegate { ShowWindow(); });
        menu.Items.Add("Quit", null, delegate { reallyQuit = true; Close(); });
        tray.ContextMenuStrip = menu;

        timer = new System.Windows.Forms.Timer();
        timer.Interval = 300;
        timer.Tick += delegate { RefreshButtons(); };
        timer.Start();

        ActiveControl = null;
        loading = false;
        RefreshButtons();
        InstallHook();
    }

    // the title bar too (Windows 10 and 11; older ones keep theirs)
    protected override void OnHandleCreated(EventArgs e)
    {
        base.OnHandleCreated(e);
        int yes = 1;
        try { if (Native.DwmSetWindowAttribute(Handle, 20, ref yes, 4) != 0) Native.DwmSetWindowAttribute(Handle, 19, ref yes, 4); } catch { }
    }

    void Save()
    {
        if (loading) return;
        try
        {
            File.WriteAllLines(SettingsPath(), new string[] {
                "slot=" + slotBox.Text, "start=" + startBox.Text, "buy=" + buyBox.Text,
                "minutes=" + minutesBox.Text, "on=" + (isOn ? "1" : "0") });
        }
        catch { }
    }

    // null = the numbers are fine
    string Problem()
    {
        long slot, start, buy = 0;
        int minutes;
        if (!long.TryParse(slotBox.Text, out slot) || slot < 1 || slot > 60) return "Slot must be a number from 1 up.";
        if (!long.TryParse(startBox.Text, out start) || start <= 0) return "Type a starting price.";
        if (long.TryParse(buyBox.Text, out buy) && buy > 0 && buy <= start) return "Buy now must be higher than the starting price (or 0).";
        if (!int.TryParse(minutesBox.Text, out minutes) || (minutes != 15 && minutes != 30 && minutes != 60 && minutes != 120)) return "Minutes must be 15, 30, 60 or 120.";
        return null;
    }

    void RefreshButtons()
    {
        if (worker != null && !worker.IsAlive) { worker = null; started = false; }   // the macro ended by itself
        onButton.Enabled = !isOn;
        offButton.Enabled = isOn;
        startButton.Enabled = !started;
        stopButton.Enabled = started;
    }

    // The buttons always switch. With bad numbers the macro just does not run.
    public void StartMacro()
    {
        if (started) return;
        started = true;
        RefreshButtons();
        if (Problem() != null) return;
        Save();
        int slot = int.Parse(slotBox.Text), minutes = int.Parse(minutesBox.Text);
        string start = startBox.Text;
        long buyNumber;
        string buy = long.TryParse(buyBox.Text, out buyNumber) && buyNumber > 0 ? buyBox.Text : "";
        Macro.StopAsked = false;
        worker = new Thread(delegate() { Macro.Run(slot, start, buy, minutes); });
        worker.IsBackground = true;
        worker.Start();
    }

    void StopMacro()
    {
        Macro.StopAsked = true;
        started = false;
        worker = null;
        RefreshButtons();
    }

    void ShowWindow()
    {
        Show();
        WindowState = FormWindowState.Normal;
        tray.Visible = false;
        Activate();
        Native.SetForegroundWindow(Handle);
    }

    // Closing while On keeps it listening for the ' key: it hides to the icons next to the clock.
    protected override void OnFormClosing(FormClosingEventArgs e)
    {
        if (isOn && !reallyQuit && e.CloseReason == CloseReason.UserClosing)
        {
            e.Cancel = true;
            Hide();
            tray.Visible = true;
            return;
        }
        Macro.StopAsked = true;
        tray.Visible = false;
        base.OnFormClosing(e);
    }

    // ---------- the ' key (start) and Backspace (stop) ----------
    void InstallHook()
    {
        hookProc = new HookProc(OnKey);
        try
        {
            using (Process me = Process.GetCurrentProcess())
            using (ProcessModule module = me.MainModule)
            {
                hook = Native.SetWindowsHookEx(13, hookProc, Native.GetModuleHandle(module.ModuleName), 0);
            }
        }
        catch { }
    }

    static IntPtr OnKey(int code, IntPtr wParam, IntPtr lParam)
    {
        try
        {
            if (code >= 0 && theForm != null)
            {
                int message = wParam.ToInt32();
                KBDLLHOOKSTRUCT k = (KBDLLHOOKSTRUCT)Marshal.PtrToStructure(lParam, typeof(KBDLLHOOKSTRUCT));
                bool own = (k.flags & 0x10) != 0 || k.dwExtraInfo == Macro.OwnTag;    // typed by a program, not by the keyboard
                if (!own && (message == 0x100 || message == 0x104))
                {
                    if (k.vkCode == 8) Macro.StopAsked = true;      // Backspace
                    else if (theForm.IsQuote(k.vkCode))
                    {
                        if (!theForm.quoteDown && theForm.isOn && Native.RobloxInFront()) theForm.StartMacro();
                        theForm.quoteDown = true;
                    }
                }
                else if (!own && (message == 0x101 || message == 0x105))
                {
                    if (theForm.IsQuote(k.vkCode)) theForm.quoteDown = false;
                }
            }
        }
        catch { }
        return Native.CallNextHookEx(hook, code, wParam, lParam);
    }

    // Is this the key that types ' on the keyboard layout in use (without Shift)?
    bool IsQuote(uint vk)
    {
        if ((Native.GetAsyncKeyState(0x10) & 0x8000) != 0) return false;
        uint pid;
        uint thread = Native.GetWindowThreadProcessId(Native.GetForegroundWindow(), out pid);
        uint ch = Native.MapVirtualKeyEx(vk, 2, Native.GetKeyboardLayout(thread)) & 0xFFFF;
        return ch == 39;
    }

    [STAThread]
    static void Main()
    {
        // Opening it a second time shows the window of the one already running.
        bool first;
        EventWaitHandle showSignal = new EventWaitHandle(false, EventResetMode.AutoReset, "AuctionMacro.show", out first);
        if (!first) { showSignal.Set(); return; }

        Native.SetProcessDPIAware();
        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);
        MainForm form = new MainForm();
        Thread listener = new Thread(delegate()
        {
            while (true)
            {
                showSignal.WaitOne();
                try { form.BeginInvoke(new MethodInvoker(form.ShowWindow)); } catch { }
            }
        });
        listener.IsBackground = true;
        listener.Start();
        Application.Run(form);
    }
}
