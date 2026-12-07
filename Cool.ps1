$ErrorActionPreference = 'Stop'
$base = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
$root = Join-Path $base 'NthBridge'
New-Item -ItemType Directory -Force -Path $root | Out-Null
$enc = New-Object System.Text.UTF8Encoding($false)

function Write-File([string]$rel, [string]$content) {
    $p = Join-Path $root $rel
    $dir = Split-Path $p -Parent
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    [System.IO.File]::WriteAllText($p, $content, $enc)
}

Write-File 'src\NthBridge.csproj' @'
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <OutputType>WinExe</OutputType>
    <TargetFramework>net8.0-windows10.0.19041.0</TargetFramework>
    <TargetPlatformMinVersion>10.0.17763.0</TargetPlatformMinVersion>
    <UseWindowsForms>true</UseWindowsForms>
    <Nullable>enable</Nullable>
    <ImplicitUsings>enable</ImplicitUsings>
    <Platforms>x64</Platforms>
    <PlatformTarget>x64</PlatformTarget>
    <RuntimeIdentifier>win-x64</RuntimeIdentifier>
    <SelfContained>true</SelfContained>
    <PublishSingleFile>true</PublishSingleFile>
    <IncludeNativeLibrariesForSelfExtract>true</IncludeNativeLibrariesForSelfExtract>
    <EnableCompressionInSingleFile>true</EnableCompressionInSingleFile>
    <InvariantGlobalization>true</InvariantGlobalization>
    <SatelliteResourceLanguages>en</SatelliteResourceLanguages>
    <ApplicationManifest>app.manifest</ApplicationManifest>
    <AssemblyName>NthBridge</AssemblyName>
    <Version>1.0.0</Version>
    <DebugType>embedded</DebugType>
  </PropertyGroup>
</Project>
'@

Write-File 'src\app.manifest' @'
<?xml version="1.0" encoding="utf-8"?>
<assembly manifestVersion="1.0" xmlns="urn:schemas-microsoft-com:asm.v1">
  <trustInfo xmlns="urn:schemas-microsoft-com:asm.v2">
    <security><requestedPrivileges>
      <requestedExecutionLevel level="asInvoker" uiAccess="false"/>
    </requestedPrivileges></security>
  </trustInfo>
  <compatibility xmlns="urn:schemas-microsoft-com:compatibility.v1">
    <application>
      <supportedOS Id="{8e0f7a12-bfb3-4fe8-b9a5-48fd50a15a9a}"/>
    </application>
  </compatibility>
  <application xmlns="urn:schemas-microsoft-com:asm.v3">
    <windowsSettings>
      <dpiAwareness xmlns="http://schemas.microsoft.com/SMI/2016/WindowsSettings">PerMonitorV2</dpiAwareness>
    </windowsSettings>
  </application>
</assembly>
'@

Write-File 'src\Native\NativeMethods.cs' @'
using System.Runtime.InteropServices;

namespace NthBridge.Native;

internal static class NativeMethods
{
    public const int WH_KEYBOARD_LL = 13, WH_MOUSE_LL = 14;
    public const int WM_INPUT = 0x00FF, WM_QUIT = 0x0012;
    public const int WM_MOUSEMOVE = 0x200, WM_LBUTTONDOWN = 0x201, WM_LBUTTONUP = 0x202,
        WM_RBUTTONDOWN = 0x204, WM_RBUTTONUP = 0x205, WM_MBUTTONDOWN = 0x207, WM_MBUTTONUP = 0x208,
        WM_MOUSEWHEEL = 0x20A, WM_XBUTTONDOWN = 0x20B, WM_XBUTTONUP = 0x20C, WM_MOUSEHWHEEL = 0x20E;
    public const int WM_APP_STOP = 0x8001, WM_APP_RECONCILE = 0x8002;
    public const uint LLKHF_EXTENDED = 0x01, LLKHF_INJECTED = 0x10, LLKHF_UP = 0x80;
    public const uint LLMHF_INJECTED = 0x01;
    public const uint RIDEV_REMOVE = 0x01, RIDEV_INPUTSINK = 0x100;
    public const uint RID_INPUT = 0x10000003;
    public const uint RIM_TYPEMOUSE = 0;
    public const ushort MOUSE_MOVE_RELATIVE = 0, MOUSE_MOVE_ABSOLUTE = 1;
    public const int HWND_MESSAGE = -3;
    public const short VK_CONTROL = 0x11, VK_MENU = 0x12, VK_Q = 0x51;

    public delegate IntPtr HookProc(int nCode, IntPtr wParam, IntPtr lParam);

    [StructLayout(LayoutKind.Sequential)]
    public struct RAWINPUTDEVICE { public ushort usUsagePage, usUsage; public uint dwFlags; public IntPtr hwndTarget; }

    [StructLayout(LayoutKind.Sequential)]
    public struct RAWINPUTHEADER { public uint dwType, dwSize; public IntPtr hDevice, wParam; }

    [StructLayout(LayoutKind.Sequential)]
    public struct RAWMOUSE
    {
        public ushort usFlags; public ushort _pad;
        public ushort usButtonFlags, usButtonData;
        public uint ulRawButtons; public int lLastX, lLastY; public uint ulExtraInformation;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct RAWINPUT { public RAWINPUTHEADER header; public RAWMOUSE mouse; }

    [StructLayout(LayoutKind.Sequential)]
    public struct KBDLLHOOKSTRUCT { public uint vkCode, scanCode, flags, time; public IntPtr dwExtraInfo; }

    [StructLayout(LayoutKind.Sequential)]
    public struct POINT { public int x, y; }

    [StructLayout(LayoutKind.Sequential)]
    public struct MSLLHOOKSTRUCT { public POINT pt; public uint mouseData, flags, time; public IntPtr dwExtraInfo; }

    [StructLayout(LayoutKind.Sequential)]
    public struct RECT { public int left, top, right, bottom; }

    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool RegisterRawInputDevices([In] RAWINPUTDEVICE[] devices, uint count, uint size);

    [DllImport("user32.dll", SetLastError = true)]
    public static extern uint GetRawInputData(IntPtr hRawInput, uint uiCommand, IntPtr pData, ref uint pcbSize, uint cbSizeHeader);

    [DllImport("user32.dll", SetLastError = true)]
    public static extern IntPtr SetWindowsHookExW(int idHook, HookProc lpfn, IntPtr hMod, uint dwThreadId);

    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool UnhookWindowsHookEx(IntPtr hhk);

    [DllImport("user32.dll")]
    public static extern IntPtr CallNextHookEx(IntPtr hhk, int nCode, IntPtr wParam, IntPtr lParam);

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)]
    public static extern IntPtr GetModuleHandleW(string? lpModuleName);

    [DllImport("user32.dll")]
    public static extern short GetAsyncKeyState(int vKey);

    [DllImport("user32.dll")]
    public static extern bool PostMessageW(IntPtr hWnd, int msg, IntPtr wParam, IntPtr lParam);

    [DllImport("user32.dll")]
    public static extern bool GetCursorPos(out POINT pt);

    [DllImport("user32.dll")]
    public static extern bool ClipCursor([In] ref RECT rect);

    [DllImport("user32.dll")]
    public static extern bool ClipCursor(IntPtr rect); // NULL = release

    [DllImport("kernel32.dll")]
    public static extern bool AttachConsole(uint dwProcessId);

    [DllImport("kernel32.dll")]
    public static extern bool AllocConsole();
}
'@

Write-File 'src\Input\HidMap.cs' @'
namespace NthBridge.Input;

// Virtual-key -> HID Usage (Keyboard/Keypad page 0x07). 0 = unmapped.
internal static class HidMap
{
    static readonly byte[] VkToUsage = Build();

    static byte[] Build()
    {
        var t = new byte[256];
        for (int v = 0x41; v <= 0x5A; v++) t[v] = (byte)(0x04 + v - 0x41); // A-Z
        for (int v = 0x31; v <= 0x39; v++) t[v] = (byte)(0x1E + v - 0x31); // 1-9
        t[0x30] = 0x27; // 0
        t[0x0D] = 0x28; t[0x1B] = 0x29; t[0x08] = 0x2A; t[0x09] = 0x2B; t[0x20] = 0x2C;
        t[0xBD] = 0x2D; t[0xBB] = 0x2E; t[0xDB] = 0x2F; t[0xDD] = 0x30; t[0xDC] = 0x31;
        t[0xBA] = 0x33; t[0xDE] = 0x34; t[0xC0] = 0x35; t[0xBC] = 0x36; t[0xBE] = 0x37; t[0xBF] = 0x38;
        t[0x14] = 0x39; // CapsLock
        for (int v = 0x70; v <= 0x7B; v++) t[v] = (byte)(0x3A + v - 0x70); // F1-F12
        t[0x2C] = 0x46; t[0x91] = 0x47; t[0x13] = 0x48;
        t[0x2D] = 0x49; t[0x24] = 0x4A; t[0x21] = 0x4B; t[0x2E] = 0x4C; t[0x23] = 0x4D; t[0x22] = 0x4E;
        t[0x27] = 0x4F; t[0x25] = 0x50; t[0x28] = 0x51; t[0x26] = 0x52;
        t[0x90] = 0x53; t[0x6F] = 0x54; t[0x6A] = 0x55; t[0x6D] = 0x56; t[0x6B] = 0x57;
        for (int v = 0x61; v <= 0x69; v++) t[v] = (byte)(0x59 + v - 0x61); // Numpad 1-9
        t[0x60] = 0x62; t[0x6E] = 0x63; t[0xE2] = 0x64; t[0x5D] = 0x65;
        return t;
    }

    public static byte Usage(uint vk, bool extended)
    {
        if (vk == 0x0D && extended) return 0x58; // Numpad Enter
        return vk < 256 ? VkToUsage[vk] : (byte)0;
    }

    // Returns modifier bit (0-7) or -1.
    public static int ModifierBit(uint vk) => vk switch
    {
        0xA2 => 0, 0xA0 => 1, 0xA4 => 2, 0x5B => 3,
        0xA3 => 4, 0xA1 => 5, 0xA5 => 6, 0x5C => 7,
        _ => -1
    };

    // VK -> Consumer page usage (0 = none).
    public static ushort Consumer(uint vk) => vk switch
    {
        0xAD => 0x00E2, 0xAE => 0x00EA, 0xAF => 0x00E9,
        0xB0 => 0x00B5, 0xB1 => 0x00B6, 0xB2 => 0x00B7, 0xB3 => 0x00CD,
        _ => 0
    };
}

public interface IInputTarget
{
    void OnKeyboard(byte[] state8, long ts);
    void OnConsumer(ushort usage, long ts);
    void OnMouseButtons(byte buttons, long ts);
    void OnMouseDelta(int dx, int dy, long ts);
    void OnWheel(int detents, int pan, long ts);
    void OnEmergency();
}
'@

Write-File 'src\Input\InputCapture.cs' @'
using System.Diagnostics;
using System.Runtime.InteropServices;
using NthBridge.Native;
using static NthBridge.Native.NativeMethods;

namespace NthBridge.Input;

// Owns a dedicated input thread: Raw Input (relative mouse) + LL hooks (keys, buttons, blocking).
// Nothing is captured until Start() is called. Stop() restores local control immediately.
public sealed class InputCapture
{
    Thread? _thread;
    InputSink? _sink;
    ManualResetEventSlim? _ready;
    string? _startError;
    volatile bool _forwarding;
    IInputTarget? _target;

    IntPtr _kbdHook, _mouseHook;
    HookProc? _kbdProc, _mouseProc; // rooted to prevent GC
    IntPtr _rawBuf;
    readonly List<(byte vk, bool ext, byte usage)> _pressed = new();
    byte _mods;
    byte _buttons;
    ushort _consumer;
    int _wheelAcc, _panAcc;
    int _lastAbsX, _lastAbsY; bool _absValid;
    int _overflowCount;

    public int OverflowCount => _overflowCount;

    public string? Start(IInputTarget target)
    {
        if (_thread != null) return null;
        _target = target;
        _startError = null;
        _pressed.Clear(); _mods = 0; _buttons = 0; _consumer = 0;
        _wheelAcc = 0; _panAcc = 0; _absValid = false; _overflowCount = 0;
        _rawBuf = Marshal.AllocHGlobal(64);
        _ready = new ManualResetEventSlim(false);
        _thread = new Thread(InputThreadMain) { IsBackground = true, Name = "NthBridge.Input" };
        _thread.SetApartmentState(ApartmentState.STA);
        _forwarding = true;
        _thread.Start();
        _ready.Wait(3000);
        if (_startError != null) { Stop(); return _startError; }
        return null;
    }

    public void Stop()
    {
        _forwarding = false; // hooks pass through instantly, even before unhook
        ClipCursor(IntPtr.Zero);
        var t = _thread;
        if (t != null && t.IsAlive)
        {
            var h = _sink?.Handle ?? IntPtr.Zero;
            if (h != IntPtr.Zero) PostMessageW(h, WM_APP_STOP, IntPtr.Zero, IntPtr.Zero);
            t.Join(1500);
        }
        _thread = null; _sink = null;
    }

    public void PollSafety()
    {
        var h = _sink?.Handle ?? IntPtr.Zero;
        if (_forwarding && h != IntPtr.Zero) PostMessageW(h, WM_APP_RECONCILE, IntPtr.Zero, IntPtr.Zero);
    }

    void InputThreadMain()
    {
        try
        {
            _sink = new InputSink(this);
            _sink.CreateHandle(new CreateParams { Parent = (IntPtr)HWND_MESSAGE });

            var rid = new RAWINPUTDEVICE[]
            {
                new() { usUsagePage = 0x01, usUsage = 0x02, dwFlags = RIDEV_INPUTSINK, hwndTarget = _sink.Handle }
            };
            if (!RegisterRawInputDevices(rid, 1, (uint)Marshal.SizeOf<RAWINPUTDEVICE>()))
            { _startError = "RegisterRawInputDevices failed: " + Marshal.GetLastWin32Error(); _ready!.Set(); return; }

            _kbdProc = KbdHook; _mouseProc = MouseHook;
            IntPtr hMod = GetModuleHandleW(null);
            _kbdHook = SetWindowsHookExW(WH_KEYBOARD_LL, _kbdProc, hMod, 0);
            _mouseHook = SetWindowsHookExW(WH_MOUSE_LL, _mouseProc, hMod, 0);
            if (_kbdHook == IntPtr.Zero || _mouseHook == IntPtr.Zero)
            { _startError = "SetWindowsHookEx failed: " + Marshal.GetLastWin32Error(); _ready!.Set(); return; }

            // Pin local cursor (1x1) so relative movement goes only to the iPad.
            if (GetCursorPos(out POINT p))
            {
                var r = new RECT { left = p.x, top = p.y, right = p.x + 1, bottom = p.y + 1 };
                ClipCursor(ref r);
            }
            _ready!.Set();
            Application.Run(); // message loop for hooks + raw input; exits via WM_APP_STOP
        }
        catch (Exception ex) { _startError = ex.Message; _ready?.Set(); }
        finally { CleanupOnThread(); }
    }

    void CleanupOnThread()
    {
        _forwarding = false;
        if (_kbdHook != IntPtr.Zero) { UnhookWindowsHookEx(_kbdHook); _kbdHook = IntPtr.Zero; }
        if (_mouseHook != IntPtr.Zero) { UnhookWindowsHookEx(_mouseHook); _mouseHook = IntPtr.Zero; }
        var rid = new RAWINPUTDEVICE[] { new() { usUsagePage = 0x01, usUsage = 0x02, dwFlags = RIDEV_REMOVE, hwndTarget = IntPtr.Zero } };
        RegisterRawInputDevices(rid, 1, (uint)Marshal.SizeOf<RAWINPUTDEVICE>());
        ClipCursor(IntPtr.Zero);
        if (_rawBuf != IntPtr.Zero) { Marshal.FreeHGlobal(_rawBuf); _rawBuf = IntPtr.Zero; }
        _sink?.DestroyHandle();
    }

    internal void OnStopMessage() => Application.ExitThread();

    // Fixes missed key-ups (e.g., Ctrl+Alt+Del secure screen, hook timeouts) -> no stuck keys.
    internal void Reconcile()
    {
        if (!_forwarding) return;
        bool changed = false;
        for (int i = _pressed.Count - 1; i >= 0; i--)
        {
            if ((GetAsyncKeyState(_pressed[i].vk) & 0x8000) == 0) { _pressed.RemoveAt(i); changed = true; }
        }
        for (int bit = 0; bit < 8; bit++)
        {
            int vk = bit switch { 0 => 0xA2, 1 => 0xA0, 2 => 0xA4, 3 => 0x5B, 4 => 0xA3, 5 => 0xA1, 6 => 0xA5, _ => 0x5C };
            if ((_mods & (1 << bit)) != 0 && (GetAsyncKeyState(vk) & 0x8000) == 0) { _mods &= (byte)~(1 << bit); changed = true; }
        }
        if (changed) EmitKeyboard();
    }

    void EmitKeyboard()
    {
        var s = new byte[8];
        s[0] = _mods;
        for (int i = 0; i < _pressed.Count && i < 6; i++) s[2 + i] = _pressed[i].usage;
        _target?.OnKeyboard(s, Stopwatch.GetTimestamp());
    }

    IntPtr KbdHook(int nCode, IntPtr wParam, IntPtr lParam)
    {
        if (nCode >= 0 && _forwarding)
        {
            var k = Marshal.PtrToStructure<KBDLLHOOKSTRUCT>(lParam);
            if ((k.flags & LLKHF_INJECTED) != 0) return CallNextHookEx(_kbdHook, nCode, wParam, lParam); // ignore synthetic
            bool up = (k.flags & LLKHF_UP) != 0;
            bool ext = (k.flags & LLKHF_EXTENDED) != 0;

            if (!up && k.vkCode == VK_Q &&
                (GetAsyncKeyState(VK_CONTROL) & 0x8000) != 0 && (GetAsyncKeyState(VK_MENU) & 0x8000) != 0)
            {
                _target?.OnEmergency();
                return 1;
            }

            int mod = HidMap.ModifierBit(k.vkCode);
            if (mod >= 0)
            {
                byte bit = (byte)(1 << mod);
                if (up) { if ((_mods & bit) != 0) { _mods &= (byte)~bit; EmitKeyboard(); } }
                else if ((_mods & bit) == 0) { _mods |= bit; EmitKeyboard(); }
                return 1;
            }

            ushort con = HidMap.Consumer(k.vkCode);
            if (con != 0)
            {
                ushort val = up ? (ushort)0 : con;
                if (val != _consumer) { _consumer = val; _target?.OnConsumer(val, Stopwatch.GetTimestamp()); }
                return 1;
            }

            byte usage = HidMap.Usage(k.vkCode, ext);
            if (usage != 0)
            {
                if (up)
                {
                    int idx = _pressed.FindIndex(p => p.vk == (byte)k.vkCode && p.ext == ext);
                    if (idx >= 0) { _pressed.RemoveAt(idx); EmitKeyboard(); }
                }
                else if (!_pressed.Exists(p => p.vk == (byte)k.vkCode && p.ext == ext))
                {
                    if (_pressed.Count < 6) { _pressed.Add(((byte)k.vkCode, ext, usage)); EmitKeyboard(); }
                    else _overflowCount++; // 6KRO limit; existing held keys are never dropped
                }
            }
            return 1; // swallow local
        }
        return CallNextHookEx(_kbdHook, nCode, wParam, lParam);
    }

    IntPtr MouseHook(int nCode, IntPtr wParam, IntPtr lParam)
    {
        if (nCode >= 0 && _forwarding)
        {
            var m = Marshal.PtrToStructure<MSLLHOOKSTRUCT>(lParam);
            if ((m.flags & LLMHF_INJECTED) != 0) return CallNextHookEx(_mouseHook, nCode, wParam, lParam);
            int msg = wParam.ToInt32();
            long ts = Stopwatch.GetTimestamp();

            switch (msg)
            {
                case WM_MOUSEMOVE:
                    return CallNextHookEx(_mouseHook, nCode, wParam, lParam); // cursor is pinned; deltas come from Raw Input
                case WM_LBUTTONDOWN: SetButton(0, true, ts); return 1;
                case WM_LBUTTONUP: SetButton(0, false, ts); return 1;
                case WM_RBUTTONDOWN: SetButton(1, true, ts); return 1;
                case WM_RBUTTONUP: SetButton(1, false, ts); return 1;
                case WM_MBUTTONDOWN: SetButton(2, true, ts); return 1;
                case WM_MBUTTONUP: SetButton(2, false, ts); return 1;
                case WM_XBUTTONDOWN: SetButton((short)((m.mouseData >> 16) & 0xFFFF) == 1 ? 3 : 4, true, ts); return 1;
                case WM_XBUTTONUP: SetButton((short)((m.mouseData >> 16) & 0xFFFF) == 1 ? 3 : 4, false, ts); return 1;
                case WM_MOUSEWHEEL:
                    _wheelAcc += (short)((m.mouseData >> 16) & 0xFFFF);
                    int d = _wheelAcc / 120; _wheelAcc %= 120;
                    if (d != 0) _target?.OnWheel(d, 0, ts);
                    return 1;
                case WM_MOUSEHWHEEL:
                    _panAcc += (short)((m.mouseData >> 16) & 0xFFFF);
                    int p = _panAcc / 120; _panAcc %= 120;
                    if (p != 0) _target?.OnWheel(0, p, ts);
                    return 1;
            }
        }
        return CallNextHookEx(_mouseHook, nCode, wParam, lParam);
    }

    void SetButton(int bit, bool down, long ts)
    {
        byte mask = (byte)(1 << bit);
        byte next = down ? (byte)(_buttons | mask) : (byte)(_buttons & ~mask);
        if (next != _buttons) { _buttons = next; _target?.OnMouseButtons(next, ts); }
    }

    internal void HandleRawInput(IntPtr hRawInput)
    {
        if (!_forwarding) return;
        uint size = 64;
        uint headerSize = (uint)Marshal.SizeOf<RAWINPUTHEADER>();
        if (GetRawInputData(hRawInput, RID_INPUT, _rawBuf, ref size, headerSize) == 0 || size == 0) return;
        var ri = Marshal.PtrToStructure<RAWINPUT>(_rawBuf);
        if (ri.header.dwType != RIM_TYPEMOUSE) return;

        int dx, dy;
        if ((ri.mouse.usFlags & MOUSE_MOVE_ABSOLUTE) != 0)
        {
            if (!_absValid) { _lastAbsX = ri.mouse.lLastX; _lastAbsY = ri.mouse.lLastY; _absValid = true; return; }
            dx = ri.mouse.lLastX - _lastAbsX; dy = ri.mouse.lLastY - _lastAbsY;
            _lastAbsX = ri.mouse.lLastX; _lastAbsY = ri.mouse.lLastY;
        }
        else { _absValid = false; dx = ri.mouse.lLastX; dy = ri.mouse.lLastY; }

        if (dx != 0 || dy != 0) _target?.OnMouseDelta(dx, dy, Stopwatch.GetTimestamp());
    }

    sealed class InputSink : NativeWindow
    {
        readonly InputCapture _owner;
        public InputSink(InputCapture owner) => _owner = owner;
        protected override void WndProc(ref Message m)
        {
            switch (m.Msg)
            {
                case WM_INPUT: _owner.HandleRawInput(m.LParam); break;
                case WM_APP_STOP: _owner.OnStopMessage(); break;
                case WM_APP_RECONCILE: _owner.Reconcile(); break;
            }
            base.WndProc(ref m);
        }
    }
}
'@

Write-File 'src\Ble\HidDescriptor.cs' @'
namespace NthBridge.Ble;

// HID Report Map: Report ID 1 = boot-style keyboard (6KRO + modifiers + LEDs),
// ID 2 = relative mouse (5 buttons, 16-bit X/Y, wheel, AC pan), ID 3 = consumer control.
internal static class HidDescriptor
{
    public static readonly byte[] ReportMap =
    {
        // Keyboard
        0x05,0x01, 0x09,0x06, 0xA1,0x01, 0x85,0x01,
        0x05,0x07, 0x19,0xE0, 0x29,0xE7, 0x15,0x00, 0x25,0x01,
        0x75,0x01, 0x95,0x08, 0x81,0x02,                   // modifiers
        0x95,0x01, 0x75,0x08, 0x81,0x01,                   // reserved
        0x95,0x06, 0x75,0x08, 0x15,0x00, 0x26,0x65,0x00,
        0x05,0x07, 0x19,0x00, 0x29,0x65, 0x81,0x00,        // 6 key array
        0x05,0x08, 0x19,0x01, 0x29,0x05, 0x95,0x05, 0x75,0x01,
        0x91,0x02, 0x95,0x01, 0x75,0x03, 0x91,0x01,        // LEDs
        0xC0,
        // Mouse
        0x05,0x01, 0x09,0x02, 0xA1,0x01, 0x85,0x02, 0x09,0x01, 0xA1,0x00,
        0x05,0x09, 0x19,0x01, 0x29,0x05, 0x15,0x00, 0x25,0x01,
        0x95,0x05, 0x75,0x01, 0x81,0x02, 0x95,0x01, 0x75,0x03, 0x81,0x01,
        0x05,0x01, 0x09,0x30, 0x09,0x31,
        0x16,0x01,0x80, 0x26,0xFF,0x7F, 0x75,0x10, 0x95,0x02, 0x81,0x06, // X,Y rel 16-bit
        0x09,0x38, 0x15,0x81, 0x25,0x7F, 0x75,0x08, 0x95,0x01, 0x81,0x06, // wheel
        0x05,0x0C, 0x0A,0x38,0x02, 0x15,0x81, 0x25,0x7F,
        0x75,0x08, 0x95,0x01, 0x81,0x06,                   // AC pan
        0xC0, 0xC0,
        // Consumer control
        0x05,0x0C, 0x09,0x01, 0xA1,0x01, 0x85,0x03,
        0x15,0x00, 0x26,0xFF,0x03, 0x19,0x00, 0x2A,0xFF,0x03,
        0x75,0x10, 0x95,0x01, 0x81,0x00,
        0xC0
    };

    // HID Information: bcdHID 1.11, country 0, flags = NormallyConnectable.
    public static readonly byte[] HidInfo = { 0x11, 0x01, 0x00, 0x02 };
    // PnP ID: USB-IF source, unregistered local VID/PID (placeholder, documented).
    public static readonly byte[] PnpId = { 0x02, 0x00, 0x00, 0x01, 0x00, 0x00, 0x01 };
    public static readonly byte[] ProtocolModeReport = { 0x01 };
    public static readonly byte[] BatteryLevel = { 100 };
}
'@

Write-File 'src\Ble\AdapterProbe.cs' @'
using Windows.Devices.Bluetooth;
using Windows.Devices.Radios;

namespace NthBridge.Ble;

public static class AdapterProbe
{
    public static async Task<List<string>> GetLinesAsync()
    {
        var lines = new List<string>();
        try
        {
            var a = await BluetoothAdapter.GetDefaultAsync();
            if (a == null) { lines.Add("FAIL: no default Bluetooth adapter (missing radio or Bluetooth off)."); return lines; }
            lines.Add($"Adapter address: {a.BluetoothAddress:X12}");
            lines.Add($"Classic supported: {a.IsClassicSupported}");
            lines.Add($"BLE supported: {a.IsLowEnergySupported}");
            lines.Add($"Central role: {a.IsCentralRoleSupported}");
            lines.Add($"Peripheral role: {a.IsPeripheralRoleSupported}  <-- REQUIRED for NthBridge");
            lines.Add($"LE Secure Connections: {a.AreLowEnergySecureConnectionsSupported}");
            lines.Add($"Classic Secure Connections: {a.AreClassicSecureConnectionsSupported}");
            lines.Add(a.IsLowEnergySupported && a.IsPeripheralRoleSupported
                ? "PASS: adapter can act as BLE peripheral (HOGP possible)."
                : "FAIL: hardware/driver limitation — no software workaround exists.");
        }
        catch (Exception ex) { lines.Add("FAIL: adapter query threw: " + ex.Message); }

        try
        {
            foreach (var r in await Radio.GetRadiosAsync())
                if (r.Kind == RadioKind.Bluetooth)
                    lines.Add($"Bluetooth radio state: {r.State}");
        }
        catch { /* radio enumeration optional */ }
        return lines;
    }
}
'@

Write-File 'src\Ble\HidPeripheral.cs' @'
using System.Collections.Concurrent;
using System.Diagnostics;
using Windows.Devices.Bluetooth;
using Windows.Devices.Bluetooth.GenericAttributeProfile;
using Windows.Devices.Enumeration;
using Windows.Storage.Streams;
using NthBridge.Input;

namespace NthBridge.Ble;

// Genuine HOGP peripheral over the Windows GATT server API.
// No connection is ever reported as successful unless a client actually subscribes.
public sealed class HidPeripheral : IInputTarget, IDisposable
{
    GattServiceProvider? _hid, _dis, _bat;
    GattLocalCharacteristic? _kbd, _mouse, _consumer;
    readonly ConcurrentQueue<(byte[] s, long ts)> _kbdQ = new();
    readonly ConcurrentQueue<(ushort u, long ts)> _conQ = new();
    readonly ConcurrentQueue<(byte b, long ts)> _btnQ = new();
    int _dx, _dy, _wheel, _pan; long _mouseTs;
    byte _buttons;
    byte[] _lastKbd = new byte[8]; byte[] _lastMouse = new byte[7]; byte[] _lastCon = new byte[2];
    readonly AutoResetEvent _signal = new(false);
    readonly CancellationTokenSource _cts = new();
    Task? _pump;
    bool _advertiseWanted;
    readonly List<GattSession> _sessions = new();
    string? _deviceName;

    public Stats Stats { get; } = new();
    public bool HasClient => (_kbd?.SubscribedClients.Count ?? 0) > 0;
    public bool IsAdvertising => _advertiseWanted;
    public event Action<string>? Connected;
    public event Action? Disconnected;
    public event Action<string>? Log;
    public event Action? Emergency;

    public async Task<(bool ok, string msg)> InitAsync()
    {
        var adapter = await BluetoothAdapter.GetDefaultAsync();
        if (adapter == null) return (false, "No Bluetooth adapter / Bluetooth off.");
        if (!adapter.IsLowEnergySupported) return (false, "Adapter lacks BLE — hardware limitation.");
        if (!adapter.IsPeripheralRoleSupported) return (false, "Adapter/driver lacks BLE peripheral role — hardware limitation.");

        var res = await GattServiceProvider.CreateAsync(BluetoothUuidHelper.FromShortId(0x1812));
        if (res.Error != BluetoothError.Success) return (false, $"GATT server unavailable: {res.Error}");
        _hid = res.ServiceProvider;
        _hid.AdvertisementStatusChanged += (s, a) =>
            Log?.Invoke($"Advertising: {a.Status}" + (a.Status == GattServiceProviderAdvertisementStatus.Aborted ? $" ({a.Error})" : ""));

        var svc = _hid.Service;
        var enc = GattProtectionLevel.EncryptionRequired;

        await AddChar(svc, 0x2A4B, GattCharacteristicProperties.Read, HidDescriptor.ReportMap, enc); // Report Map
        await AddChar(svc, 0x2A4A, GattCharacteristicProperties.Read, HidDescriptor.HidInfo, enc);   // HID Info
        var cp = await AddChar(svc, 0x2A4C, GattCharacteristicProperties.WriteWithoutResponse, null, enc);
        cp.WriteRequested += OnAcceptWrite;                                                          // HID Control Point
        var pm = await AddChar(svc, 0x2A4E, GattCharacteristicProperties.Read | GattCharacteristicProperties.WriteWithoutResponse,
            HidDescriptor.ProtocolModeReport, enc);
        pm.WriteRequested += OnAcceptWrite;                                                          // Protocol Mode

        _kbd = await AddReport(svc, 1);
        _mouse = await AddReport(svc, 2);
        _consumer = await AddReport(svc, 3);

        try
        {
            _dis = (await GattServiceProvider.CreateAsync(BluetoothUuidHelper.FromShortId(0x180A))).ServiceProvider;
            var mw = new DataWriter(); mw.WriteString("NthBridge");
            await _dis.Service.CreateCharacteristicAsync(BluetoothUuidHelper.FromShortId(0x2A29),
                new GattLocalCharacteristicParameters { CharacteristicProperties = GattCharacteristicProperties.Read, StaticValue = mw.DetachBuffer() });
            await AddChar(_dis.Service, 0x2A50, GattCharacteristicProperties.Read, HidDescriptor.PnpId, GattProtectionLevel.Plain);
            _bat = (await GattServiceProvider.CreateAsync(BluetoothUuidHelper.FromShortId(0x180F))).ServiceProvider;
            await AddChar(_bat.Service, 0x2A19, GattCharacteristicProperties.Read, HidDescriptor.BatteryLevel, GattProtectionLevel.Plain);
        }
        catch (Exception ex) { Log?.Invoke("Optional DIS/Battery skipped: " + ex.Message); }

        _pump = Task.Run(PumpLoop);
        return (true, "Adapter OK — BLE peripheral role supported.");
    }

    static async Task<GattLocalCharacteristic> AddChar(GattLocalService svc, ushort uuid,
        GattCharacteristicProperties props, byte[]? staticVal, GattProtectionLevel prot)
    {
        var p = new GattLocalCharacteristicParameters
        { CharacteristicProperties = props, ReadProtectionLevel = prot, WriteProtectionLevel = prot };
        if (staticVal != null) p.StaticValue = Buf(staticVal);
        var r = await svc.CreateCharacteristicAsync(BluetoothUuidHelper.FromShortId(uuid), p);
        if (r.Error != BluetoothError.Success) throw new InvalidOperationException($"char 0x{uuid:X4}: {r.Error}");
        return r.Characteristic;
    }

    async Task<GattLocalCharacteristic> AddReport(GattLocalService svc, byte reportId)
    {
        var ch = await AddChar(svc, 0x2A4D,
            GattCharacteristicProperties.Read | GattCharacteristicProperties.Write |
            GattCharacteristicProperties.WriteWithoutResponse | GattCharacteristicProperties.Notify,
            null, GattProtectionLevel.EncryptionRequired);
        await ch.CreateDescriptorAsync(BluetoothUuidHelper.FromShortId(0x2908),
            new GattLocalDescriptorParameters { StaticValue = Buf(new byte[] { reportId, 0x01 }), ReadProtectionLevel = GattProtectionLevel.EncryptionRequired });
        ch.SubscribedClientsChanged += OnClientsChanged;
        ch.WriteRequested += OnAcceptWrite; // LED output / host writes: accepted, never logged
        ch.ReadRequested += async (s, args) =>
        {
            var def = args.GetDeferral();
            try { var req = await args.GetRequestAsync(); req.RespondWithValue(Buf(reportId switch { 1 => _lastKbd, 2 => _lastMouse, _ => _lastCon })); }
            finally { def.Complete(); }
        };
        return ch;
    }

    async void OnAcceptWrite(GattLocalCharacteristic sender, GattWriteRequestedEventArgs args)
    {
        var def = args.GetDeferral();
        try { var req = await args.GetRequestAsync(); req.Respond(); }
        catch { }
        finally { def.Complete(); }
    }

    public void StartAdvertising()
    {
        if (_hid == null) return;
        _advertiseWanted = true;
        try { _hid.StartAdvertising(new GattServiceProviderAdvertisingParameters { IsConnectable = true, IsDiscoverable = true }); }
        catch (Exception ex) { Log?.Invoke("StartAdvertising failed: " + ex.Message); }
    }

    public void StopAdvertising()
    {
        _advertiseWanted = false;
        try { _hid?.StopAdvertising(); } catch { }
    }

    void OnClientsChanged(GattLocalCharacteristic sender, object? args)
    {
        try
        {
            if (HasClient)
            {
                foreach (var c in _kbd!.SubscribedClients)
                {
                    var sess = c.Session;
                    lock (_sessions)
                    {
                        if (!_sessions.Contains(sess))
                        {
                            sess.MaintainConnection = true;
                            sess.SessionStatusChanged += OnSessionStatus;
                            _sessions.Add(sess);
                        }
                    }
                }
                if (_deviceName == null) _ = ResolveNameAsync();
                Connected?.Invoke(_deviceName ?? "iPad");
            }
            else
            {
                ClearPending();
                _deviceName = null;
                Disconnected?.Invoke();
                if (_advertiseWanted) StartAdvertising(); // auto-reconnect path
            }
        }
        catch (Exception ex) { Log?.Invoke("Client event error: " + ex.Message); }
    }

    async Task ResolveNameAsync()
    {
        try
        {
            GattSession? s; lock (_sessions) s = _sessions.FirstOrDefault();
            if (s == null) return;
            var di = await DeviceInformation.CreateFromIdAsync(s.DeviceId.Id);
            _deviceName = di?.Name;
            if (_deviceName != null && HasClient) Connected?.Invoke(_deviceName);
        }
        catch { }
    }

    void OnSessionStatus(GattSession sender, GattSessionStatusChangedEventArgs args)
    {
        if (args.Status == GattSessionStatus.Closed)
        {
            lock (_sessions) _sessions.Remove(sender);
            if (!HasClient)
            {
                ClearPending();
                _deviceName = null;
                Disconnected?.Invoke();
                if (_advertiseWanted) StartAdvertising();
            }
        }
    }

    // ---- IInputTarget (called on input thread; lock-free) ----
    public void OnKeyboard(byte[] state8, long ts)
    { Interlocked.Exchange(ref Stats.KbdActivity, Stopwatch.GetTimestamp()); _kbdQ.Enqueue((state8, ts)); _signal.Set(); }
    public void OnConsumer(ushort usage, long ts)
    { Interlocked.Exchange(ref Stats.KbdActivity, Stopwatch.GetTimestamp()); _conQ.Enqueue((usage, ts)); _signal.Set(); }
    public void OnMouseButtons(byte buttons, long ts)
    { Interlocked.Exchange(ref Stats.MouseActivity, Stopwatch.GetTimestamp()); _btnQ.Enqueue((buttons, ts)); _signal.Set(); }
    public void OnMouseDelta(int dx, int dy, long ts)
    {
        Interlocked.Add(ref _dx, dx); Interlocked.Add(ref _dy, dy);
        Interlocked.Exchange(ref _mouseTs, ts);
        Interlocked.Exchange(ref Stats.MouseActivity, Stopwatch.GetTimestamp());
        _signal.Set();
    }
    public void OnWheel(int detents, int pan, long ts)
    {
        Interlocked.Add(ref _wheel, detents); Interlocked.Add(ref _pan, pan);
        Interlocked.Exchange(ref _mouseTs, ts);
        Interlocked.Exchange(ref Stats.MouseActivity, Stopwatch.GetTimestamp());
        _signal.Set();
    }
    public void OnEmergency() => Emergency?.Invoke();

    void ClearPending()
    {
        while (_kbdQ.TryDequeue(out _)) { }
        while (_conQ.TryDequeue(out _)) { }
        while (_btnQ.TryDequeue(out _)) { }
        Interlocked.Exchange(ref _dx, 0); Interlocked.Exchange(ref _dy, 0);
        Interlocked.Exchange(ref _wheel, 0); Interlocked.Exchange(ref _pan, 0);
        _buttons = 0;
    }

    // Event-driven pump. Mouse deltas coalesce only while a send is in flight;
    // key/button state changes are queued individually so fast taps are never lost.
    async Task PumpLoop()
    {
        while (!_cts.IsCancellationRequested)
        {
            _signal.WaitOne(200);
            if (!HasClient) { ClearPending(); continue; }
            try
            {
                while (_kbdQ.TryDequeue(out var k)) { _lastKbd = k.s; await Send(_kbd!, k.s, k.ts, false); }
                while (_conQ.TryDequeue(out var c))
                { var b = new byte[] { (byte)c.u, (byte)(c.u >> 8) }; _lastCon = b; await Send(_consumer!, b, c.ts, false); }

                bool first = true;
                while (_btnQ.TryDequeue(out var bq))
                {
                    _buttons = bq.b;
                    int dx = first ? Interlocked.Exchange(ref _dx, 0) : 0;
                    int dy = first ? Interlocked.Exchange(ref _dy, 0) : 0;
                    int wh = first ? Interlocked.Exchange(ref _wheel, 0) : 0;
                    int pn = first ? Interlocked.Exchange(ref _pan, 0) : 0;
                    long ts = first ? Interlocked.Exchange(ref _mouseTs, 0) : 0;
                    if (ts == 0) ts = bq.ts;
                    await SendMouse(bq.b, dx, dy, wh, pn, ts);
                    first = false;
                }

                int mdx = Interlocked.Exchange(ref _dx, 0), mdy = Interlocked.Exchange(ref _dy, 0);
                int mw = Interlocked.Exchange(ref _wheel, 0), mp = Interlocked.Exchange(ref _pan, 0);
                if (mdx != 0 || mdy != 0 || mw != 0 || mp != 0)
                {
                    long ts = Interlocked.Exchange(ref _mouseTs, 0);
                    if (ts == 0) ts = Stopwatch.GetTimestamp();
                    await SendMouse(_buttons, mdx, mdy, mw, mp, ts);
                }
            }
            catch (Exception ex) { Log?.Invoke("Send error: " + ex.Message); }
        }
    }

    async Task SendMouse(byte buttons, int dx, int dy, int wheel, int pan, long ts)
    {
        short cx = (short)Math.Clamp(dx, -32767, 32767);
        short cy = (short)Math.Clamp(dy, -32767, 32767);
        var b = new byte[7];
        b[0] = buttons;
        b[1] = (byte)cx; b[2] = (byte)(cx >> 8);
        b[3] = (byte)cy; b[4] = (byte)(cy >> 8);
        b[5] = unchecked((byte)(sbyte)Math.Clamp(wheel, -127, 127));
        b[6] = unchecked((byte)(sbyte)Math.Clamp(pan, -127, 127));
        _lastMouse = b;
        await Send(_mouse!, b, ts, true);
    }

    async Task Send(GattLocalCharacteristic ch, byte[] data, long ts, bool mouse)
    {
        if (ch.SubscribedClients.Count == 0) return;
        await ch.NotifyValueAsync(Buf(data));
        Stats.RecordSend(ts, mouse);
    }

    public async Task ReleaseAsync()
    {
        ClearPending();
        if (_kbd == null) return;
        try
        {
            var t = Task.WhenAll(
                Send(_kbd, new byte[8], Stopwatch.GetTimestamp(), false),
                Send(_mouse!, new byte[7], Stopwatch.GetTimestamp(), true),
                Send(_consumer!, new byte[2], Stopwatch.GetTimestamp(), false));
            await Task.WhenAny(t, Task.Delay(400));
        }
        catch { }
    }

    static IBuffer Buf(byte[] b) { var w = new DataWriter(); w.WriteBytes(b); return w.DetachBuffer(); }

    public void Dispose()
    {
        StopAdvertising();
        _cts.Cancel(); _signal.Set();
        try { _pump?.Wait(500); } catch { }
        lock (_sessions) { foreach (var s in _sessions) s.SessionStatusChanged -= OnSessionStatus; _sessions.Clear(); }
        _hid = null; _dis = null; _bat = null;
    }
}
'@

Write-File 'src\Stats.cs' @'
using System.Diagnostics;

namespace NthBridge;

// Genuine measured counters only. Latency = input capture -> local stack send completion.
// It excludes iPad-side processing, which cannot be measured from Windows.
public sealed class Stats
{
    long _mouseSends, _kbdSends;
    public long KbdActivity, MouseActivity;
    readonly double[] _lat = new double[512];
    int _latIdx;

    public long MouseSends => Interlocked.Read(ref _mouseSends);
    public long KbdSends => Interlocked.Read(ref _kbdSends);

    public void RecordSend(long captureTs, bool mouse)
    {
        if (mouse) Interlocked.Increment(ref _mouseSends); else Interlocked.Increment(ref _kbdSends);
        double ms = (Stopwatch.GetTimestamp() - captureTs) * 1000.0 / Stopwatch.Frequency;
        if (ms < 0) ms = 0;
        _lat[Interlocked.Increment(ref _latIdx) & 511] = ms;
    }

    public (double avg, double max) Latency()
    {
        double sum = 0, max = 0; int n = 0;
        for (int i = 0; i < _lat.Length; i++)
        { double v = _lat[i]; if (v > 0 || i == (_latIdx & 511)) { sum += v; if (v > max) max = v; n++; } }
        return n == 0 ? (0, 0) : (sum / n, max);
    }
}
'@

Write-File 'src\Diagnostics.cs' @'
using Windows.Devices.Bluetooth;
using Windows.Devices.Bluetooth.GenericAttributeProfile;
using NthBridge.Ble;

namespace NthBridge;

public static class Diagnostics
{
    // Real capability test: publishes the HID service and attempts connectable advertising.
    public static async Task<List<string>> RunAsync(Action<string> log, bool smokeTest = true)
    {
        var lines = new List<string>();
        void Add(string s) { lines.Add(s); log(s); }

        Add("=== NthBridge capability diagnostic ===");
        foreach (var l in await AdapterProbe.GetLinesAsync()) Add(l);

        if (smokeTest)
        {
            Add("--- GATT HID advertising smoke test ---");
            try
            {
                var res = await GattServiceProvider.CreateAsync(BluetoothUuidHelper.FromShortId(0x1812));
                if (res.Error != BluetoothError.Success) { Add($"FAIL: GattServiceProvider.CreateAsync: {res.Error}"); }
                else
                {
                    var sp = res.ServiceProvider;
                    var tcs = new TaskCompletionSource<string>();
                    sp.AdvertisementStatusChanged += (s, a) =>
                    {
                        if (a.Status == GattServiceProviderAdvertisementStatus.Started)
                            tcs.TrySetResult("PASS: HID service advertising started (peripheral path functional).");
                        else if (a.Status == GattServiceProviderAdvertisementStatus.Aborted)
                            tcs.TrySetResult($"FAIL: advertising aborted: {a.Error}");
                    };
                    sp.StartAdvertising(new GattServiceProviderAdvertisingParameters { IsConnectable = true, IsDiscoverable = true });
                    var done = await Task.WhenAny(tcs.Task, Task.Delay(4000));
                    Add(done == tcs.Task ? tcs.Task.Result : "FAIL: advertising did not start within 4 s.");
                    sp.StopAdvertising();
                }
            }
            catch (Exception ex) { Add("FAIL: smoke test threw: " + ex.Message); }
        }
        Add("Note: iPadOS bonding acceptance and Roblox input mapping must be verified on hardware (see README).");
        return lines;
    }

    public static async Task RunConsoleAsync()
    {
        var lines = await RunAsync(Console.WriteLine);
        try { File.WriteAllLines(Path.Combine(AppContext.BaseDirectory, "NthBridge-diag.txt"), lines); } catch { }
        Console.WriteLine();
        Console.WriteLine("Report saved to NthBridge-diag.txt");
    }
}
'@

Write-File 'src\Ui\MainForm.cs' @'
using System.Diagnostics;
using NthBridge.Ble;
using NthBridge.Input;

namespace NthBridge.Ui;

public sealed class MainForm : Form
{
    readonly HidPeripheral _peripheral = new();
    readonly InputCapture _capture = new();
    bool _forwarding, _connectedLogged;
    long _lastMouse, _lastKbd, _lastTick = Stopwatch.GetTimestamp();

    readonly Label _adapter = new(), _device = new(), _interval = new(), _mouseHz = new(),
        _kbdHz = new(), _latency = new(), _emergency = new(), _status = new();
    readonly Button _pair = new(), _forward = new(), _diag = new();
    readonly Panel _kbdLed = new(), _mouseLed = new();
    readonly ListBox _log = new();
    readonly System.Windows.Forms.Timer _timer = new() { Interval = 250 };

    static readonly Color Bg = Color.FromArgb(30, 30, 30), Panel = Color.FromArgb(45, 45, 48),
        Fg = Color.FromArgb(220, 220, 220), Dim = Color.FromArgb(130, 130, 130),
        Ok = Color.FromArgb(63, 185, 80), Warn = Color.FromArgb(210, 153, 34), Err = Color.FromArgb(248, 81, 73);

    public MainForm()
    {
        Text = "NthBridge — Bluetooth HID Bridge";
        ClientSize = new Size(430, 668);
        FormBorderStyle = FormBorderStyle.FixedSingle;
        MaximizeBox = false;
        BackColor = Bg; ForeColor = Fg;
        Font = new Font("Segoe UI", 9F);

        void Place(Control c, int x, int y, int w, int h) { c.SetBounds(x, y, w, h); Controls.Add(c); }

        var title = new Label { Text = "NthBridge", Font = new Font("Segoe UI", 12F, FontStyle.Bold), AutoSize = true };
        Place(title, 10, 8, 200, 26);

        _adapter.Text = "Checking adapter…"; _adapter.ForeColor = Dim;
        Place(_adapter, 10, 40, 410, 34);

        StyleButton(_diag, "Diagnostics"); Place(_diag, 10, 80, 110, 28);
        StyleButton(_pair, "Pair / Advertise"); _pair.Enabled = false; Place(_pair, 130, 80, 150, 28);

        _device.Text = "Not connected"; Place(_device, 10, 116, 410, 20);

        StyleButton(_forward, "START FORWARDING"); _forward.Enabled = false;
        _forward.Font = new Font("Segoe UI", 10F, FontStyle.Bold);
        Place(_forward, 10, 142, 410, 36);

        var lk = new Label { Text = "Keyboard", AutoSize = true, ForeColor = Dim }; Place(lk, 10, 192, 60, 16);
        _kbdLed.BackColor = Dim; Place(_kbdLed, 74, 192, 12, 12);
        var lm = new Label { Text = "Mouse", AutoSize = true, ForeColor = Dim }; Place(lm, 110, 192, 46, 16);
        _mouseLed.BackColor = Dim; Place(_mouseLed, 160, 192, 12, 12);

        _interval.Text = "Conn. interval: set by iPadOS (not exposed to Windows peripheral API)";
        _interval.ForeColor = Dim; Place(_interval, 10, 216, 410, 18);
        _mouseHz.Text = "Mouse reports/s: —"; Place(_mouseHz, 10, 238, 410, 18);
        _kbdHz.Text = "Keyboard reports/s: —"; Place(_kbdHz, 10, 258, 410, 18);
        _latency.Text = "Latency (capture→send, local): —"; Place(_latency, 10, 278, 410, 18);

        _emergency.Text = "EMERGENCY RELEASE: Ctrl + Alt + Q\nStops forwarding, releases all keys, restores local control.";
        _emergency.ForeColor = Warn; Place(_emergency, 10, 304, 410, 34);

        var lh = new Label { Text = "Diagnostic log (never records typed content)", AutoSize = true, ForeColor = Dim };
        Place(lh, 10, 344, 410, 16);
        _log.BackColor = Panel; _log.ForeColor = Fg; _log.BorderStyle = BorderStyle.None;
        _log.IntegralHeight = false; _log.HorizontalScrollbar = true;
        Place(_log, 10, 364, 410, 260);

        _status.Text = "Idle — nothing is captured until you press START.";
        _status.ForeColor = Dim; Place(_status, 10, 634, 410, 20);

        _pair.Click += OnPair;
        _forward.Click += OnForward;
        _diag.Click += async (s, e) =>
        {
            _diag.Enabled = false;
            try { await Diagnostics.RunAsync(Log, smokeTest: !_peripheral.IsAdvertising); }
            finally { _diag.Enabled = true; }
        };
        _timer.Tick += OnTick; _timer.Start();

        _peripheral.Connected += name => Ui(() =>
        {
            _device.Text = "Connected: " + name;
            _forward.Enabled = true;
            if (!_connectedLogged) { Log("HID client subscribed (bonded). Ready to forward."); _connectedLogged = true; }
        });
        _peripheral.Disconnected += () => Ui(() =>
        {
            _connectedLogged = false;
            _device.Text = "Not connected";
            _forward.Enabled = false;
            if (_forwarding) StopForwarding("connection lost — local control restored");
        });
        _peripheral.Log += s => Ui(() => Log(s));
        _peripheral.Emergency += () => Ui(() => { if (_forwarding) StopForwarding("EMERGENCY Ctrl+Alt+Q"); });

        Load += async (s, e) =>
        {
            try
            {
                var (ok, msg) = await _peripheral.InitAsync();
                _adapter.Text = msg; _adapter.ForeColor = ok ? Ok : Err;
                _pair.Enabled = ok;
                Log(msg);
            }
            catch (Exception ex) { _adapter.Text = "Init failed: " + ex.Message; _adapter.ForeColor = Err; Log(ex.Message); }
        };
        FormClosing += (s, e) =>
        {
            if (_forwarding) StopForwarding("app closing");
            _peripheral.Dispose();
        };
    }

    void StyleButton(Button b, string text)
    {
        b.Text = text; b.FlatStyle = FlatStyle.Flat; b.BackColor = Panel; b.ForeColor = Fg;
        b.FlatAppearance.BorderColor = Color.FromArgb(70, 70, 70);
    }

    void Ui(Action a) { if (IsHandleCreated && !IsDisposed) try { BeginInvoke(a); } catch { } }

    void OnPair(object? s, EventArgs e)
    {
        if (!_peripheral.IsAdvertising)
        {
            _peripheral.StartAdvertising();
            _pair.Text = "Stop advertising";
            Log($"Advertising as '{Environment.MachineName}'. On iPad: Settings → Bluetooth → tap it. Accept any Windows pairing prompt.");
        }
        else { _peripheral.StopAdvertising(); _pair.Text = "Pair / Advertise"; Log("Advertising stopped."); }
    }

    void OnForward(object? s, EventArgs e)
    {
        if (!_forwarding)
        {
            if (!_peripheral.HasClient) { Log("No iPad connected — pair first."); return; }
            string? err = _capture.Start(_peripheral);
            if (err != null) { Log("Input capture failed: " + err); return; }
            _forwarding = true;
            _forward.Text = "STOP FORWARDING";
            _status.Text = "Forwarding — local keyboard/mouse captured. Ctrl+Alt+Q releases.";
            _status.ForeColor = Ok;
            Log("Forwarding ON. Cursor pinned locally.");
        }
        else StopForwarding("stopped by user");
    }

    void StopForwarding(string reason)
    {
        _forwarding = false;
        _capture.Stop();
        _ = _peripheral.ReleaseAsync();
        _forward.Text = "START FORWARDING";
        _status.Text = "Idle — local control restored.";
        _status.ForeColor = Dim;
        Log("Forwarding OFF — " + reason + ". All keys/buttons released.");
    }

    void OnTick(object? s, EventArgs e)
    {
        long now = Stopwatch.GetTimestamp();
        double dt = (now - _lastTick) * 1000.0 / Stopwatch.Frequency;
        if (dt <= 0) return;
        long mc = _peripheral.Stats.MouseSends, kc = _peripheral.Stats.KbdSends;
        double mhz = (mc - _lastMouse) * 1000.0 / dt, khz = (kc - _lastKbd) * 1000.0 / dt;
        _mouseHz.Text = mhz > 0.5
            ? $"Mouse reports/s: {mhz:F0}  (measured period ≈ {1000.0 / mhz:F1} ms)"
            : "Mouse reports/s: 0";
        _kbdHz.Text = $"Keyboard reports/s: {khz:F0}";
        var (avg, max) = _peripheral.Stats.Latency();
        _latency.Text = avg > 0 ? $"Latency (capture→send, local): avg {avg:F1} ms / max {max:F1} ms" : "Latency (capture→send, local): —";

        double kAge = (now - Interlocked.Read(ref _peripheral.Stats.KbdActivity)) * 1000.0 / Stopwatch.Frequency;
        double mAge = (now - Interlocked.Read(ref _peripheral.Stats.MouseActivity)) * 1000.0 / Stopwatch.Frequency;
        _kbdLed.BackColor = kAge < 150 ? Ok : Dim;
        _mouseLed.BackColor = mAge < 150 ? Ok : Dim;

        _capture.PollSafety();
        if (_forwarding && !_peripheral.HasClient) StopForwarding("link lost");
        if (_forwarding && _capture.OverflowCount > 0)
            _status.Text = $"Forwarding — 6KRO rollover limit hit {_capture.OverflowCount}× (held keys preserved).";

        _lastTick = now; _lastMouse = mc; _lastKbd = kc;
    }

    void Log(string s)
    {
        _log.Items.Add($"[{DateTime.Now:HH:mm:ss}] {s}");
        while (_log.Items.Count > 300) _log.Items.RemoveAt(0);
        _log.TopIndex = _log.Items.Count - 1;
    }
}
'@

Write-File 'src\Program.cs' @'
using NthBridge.Native;
using NthBridge.Ui;

namespace NthBridge;

internal static class Program
{
    [STAThread]
    static void Main(string[] args)
    {
        if (args.Contains("--diag"))
        {
            if (!NativeMethods.AttachConsole(unchecked((uint)-1))) NativeMethods.AllocConsole();
            Diagnostics.RunConsoleAsync().GetAwaiter().GetResult();
            return;
        }
        Application.SetHighDpiMode(HighDpiMode.PerMonitorV2);
        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);
        Application.Run(new MainForm());
    }
}
'@

Write-File 'build.bat' @'
@echo off
setlocal EnableExtensions
cd /d "%~dp0"
rem === NthBridge one-click build. No admin. Runtime is fully offline. ===
rem Build-time only: if no .NET 8+ SDK exists, the official Microsoft installer
rem script (dot.net) installs a private SDK into .tools\dotnet.

set "DOTNET_ROOT=%~dp0.tools\dotnet"
set "PATH=%DOTNET_ROOT%;%PATH%"
set NEED_SDK=1

where dotnet >nul 2>nul
if %errorlevel%==0 (
  dotnet --list-sdks 2>nul | findstr /R /C:"^8\." /C:"^9\." /C:"^10\." >nul && set NEED_SDK=0
)

if %NEED_SDK%==1 (
  echo Installing local .NET 8 SDK from Microsoft (build-time internet required^)...
  if not exist .tools mkdir .tools
  powershell -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12; Invoke-WebRequest -Uri 'https://dot.net/v1/dotnet-install.ps1' -OutFile '.tools\dotnet-install.ps1'" || goto :fail
  powershell -NoProfile -ExecutionPolicy Bypass -File ".tools\dotnet-install.ps1" -Channel 8.0 -InstallDir ".tools\dotnet" || goto :fail
)

echo Building portable win-x64 executable...
dotnet publish src\NthBridge.csproj -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true -p:EnableCompressionInSingleFile=true -o publish || goto :fail

echo.
echo BUILD OK: publish\NthBridge.exe
exit /b 0

:fail
echo.
echo BUILD FAILED — see output above.
exit /b 1
'@

Write-File 'launch.bat' @'
@echo off
cd /d "%~dp0"
if not exist publish\NthBridge.exe call build.bat || exit /b 1
start "" "publish\NthBridge.exe"
'@

Write-File 'diag.bat' @'
@echo off
cd /d "%~dp0"
if not exist publish\NthBridge.exe call build.bat || exit /b 1
start /wait "" "publish\NthBridge.exe" --diag
'@

Write-File 'README.md' @'
# NthBridge

Turns a Windows 11 laptop's keyboard/trackpad/mouse into a BLE HID keyboard+mouse
(HID over GATT) for iPadOS. Local-only, zero telemetry, zero runtime network,
no admin, no autostart, no persistence (bonding keys are stored by Windows itself,
as required by Bluetooth; the app writes nothing).

## Honest status
- Implemented with real, documented Windows APIs: GattServiceProvider (BLE peripheral),
  Raw Input (relative mouse), WH_KEYBOARD_LL / WH_MOUSE_LL (capture + local blocking).
- NOT hardware-verified by the author. Run diag.bat first. Two gates are outside the
  app's control:
  1. iPadOS must accept bonding with a Windows-published HOGP peripheral.
  2. Roblox's iPadOS client must map keyboard/mouse to gameplay (Shift Lock is a
     PC-client feature; mobile client support is limited/version-dependent).
- Windows exposes no Classic Bluetooth HID device API and no peripheral-side
  connection-interval request API. iPadOS (central) sets parameters; Apple's accessory
  guidelines allow ~11.25-15 ms for HID, so expect ~66-88 mouse reports/s, not 125.
  The UI shows measured values only.

## Build & run
1. build.bat  (installs official Microsoft .NET 8 SDK locally if missing; no admin)
2. launch.bat
3. diag.bat or the Diagnostics button: verify "Peripheral role: True" and
   "PASS: HID service advertising started". If False/FAIL -> hardware/driver limit; stop.

## Pair
1. Click "Pair / Advertise".
2. iPad: Settings -> Bluetooth -> Other Devices -> tap your PC's Bluetooth name.
3. Accept any Windows pairing confirmation prompt.
4. UI shows "Connected: <iPad name>" only after the iPad actually subscribes to HID
   reports (i.e., bonding succeeded). If pairing fails, the log shows the real stage.
To advertise under a nicer name, rename the PC (Settings -> System -> About -> Rename).

## Use
- START FORWARDING: captures keyboard+mouse. Local cursor is pinned (1x1 clip);
  keys/clicks go to the iPad only. Injected (synthetic) input is ignored, never forwarded.
- STOP / Ctrl+Alt+Q / disconnect / app close: all held keys and buttons are released
  on the iPad, hooks removed, cursor clip released, local control restored immediately.
- A 500 ms reconcile pass releases any key whose physical key-up was missed
  (e.g., after Ctrl+Alt+Del, which Windows never delivers to hooks).
- Keyboard is boot-style 6KRO + 8 modifiers (the format iPadOS reliably supports).
  More than 6 simultaneous non-modifier keys: extra presses are ignored, held keys
  are never dropped (rollover count shown). Mouse: 5 buttons, 16-bit relative X/Y,
  wheel + horizontal pan, high-resolution wheel accumulation.

## Performance design (no 60 ms timer anywhere)
- Dedicated input thread; Raw Input relative deltas (no acceleration/smoothing).
- Event-driven send pump: key/button changes are queued individually (fast taps
  preserved); mouse deltas coalesce only while a notification is in flight, then the
  next report goes out immediately. Effective rate = the BLE link cadence.
- Stats are measured: reports/s, capture->send-completion latency (local stack only;
  iPad-side processing is not measurable from Windows).

## Verification matrix (run on your hardware)
| Test | Expected | If it fails |
|---|---|---|
| diag.bat | Peripheral role True; advertising PASS | Hardware/driver limit - no fix |
| iPad pairs | "Connected: <name>" in UI | Windows/iPadOS HOGP bonding interop - platform limit; collect log |
| Notes app typing | Characters appear | App bug - report log |
| Hold W+A+Shift+Space+Q+E | All register | App bug |
| Rapid flicks | reports/s ~ 60-90, no smoothing | Check measured period; link policy limit |
| Toggle iPad Bluetooth off | Local control restored, no stuck keys | App bug |
| Ctrl+Alt+Q while holding keys | Instant release + local restore | App bug |
| Roblox (Blox Fruits / TSB) | WASD moves, mouse looks | If Notes works but Roblox doesn't -> Roblox client limit, not the bridge |

## Privacy
No network code exists in the app. Logs contain events only - never key identities,
never typed content. Nothing is written to disk except the optional diagnostic text
file (adapter capabilities only).
'@

Write-Host ""
Write-Host "Project created at: $root" -ForegroundColor Green

# Produce a real zip on your machine.
$zip = Join-Path $base 'NthBridge.zip'
if (Test-Path $zip) { Remove-Item $zip -Force }
Compress-Archive -Path (Join-Path $root '*') -DestinationPath $zip
Write-Host "Zip created at:     $zip" -ForegroundColor Green

$ans = Read-Host "Run build.bat now to compile the portable exe? (Y/N)"
if ($ans -match '^[Yy]') {
    & (Join-Path $root 'build.bat')
}
