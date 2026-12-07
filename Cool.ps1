$ErrorActionPreference = 'Stop'
$base = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
$root = Join-Path $base 'NthBridge_Auto'
New-Item -ItemType Directory -Force -Path $root | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $root 'firmware') | Out-Null
$enc = New-Object System.Text.UTF8Encoding($false)

function Write-File([string]$rel, [string]$content) {
    $p = Join-Path $root $rel
    $dir = Split-Path $p -Parent
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    [System.IO.File]::WriteAllText($p, $content, $enc)
}

Write-File 'START.bat' @'
@echo off
title NthBridge Automated Setup
color 0A

echo ==========================================
echo   NthBridge Zero-Config Environment
echo ==========================================

where python >nul 2>nul
if %errorlevel% neq 0 (
    echo [!] Python not detected. Downloading Python 3.11 Installer...
    curl -L -o python-installer.exe https://www.python.org/ftp/python/3.11.8/python-3.11.8-amd64.exe
    echo [!] Installing Python silently (Adding to PATH)...
    start /wait python-installer.exe /quiet InstallAllUsers=0 PrependPath=1 Include_pip=1
    echo [!] Python installed successfully.
    echo [!] IMPORTANT: Please close this window and run START.bat again to continue.
    pause
    exit /b
)

echo [*] Python detected. Setting up isolated environment...
if not exist venv\Scripts\python.exe python -m venv venv
call venv\Scripts\activate.bat
pip install pyserial --quiet

echo [*] Handing off to setup.py...
python setup.py
'@

Write-File 'setup.py' @'
import os
import sys
import subprocess
import urllib.request
import zipfile
import serial.tools.list_ports
import time

CLI_URL = "https://downloads.arduino.cc/arduino-cli/arduino-cli_latest_Windows_64bit.zip"
CLI_EXE = "arduino-cli.exe"
FW_VERSION = "NTHBRIDGE_FW_V2"

def run_cmd(cmd, cwd=None):
    print(f" > {cmd}")
    res = subprocess.run(cmd, shell=True, cwd=cwd, capture_output=True, text=True)
    if res.returncode != 0 and "already installed" not in res.stderr.lower():
        print(f" [Error] {res.stderr}")
    return res

def download_cli():
    if not os.path.exists(CLI_EXE):
        print("[*] Downloading Arduino CLI...")
        urllib.request.urlretrieve(CLI_URL, "cli.zip")
        with zipfile.ZipFile("cli.zip", 'r') as zip_ref:
            zip_ref.extractall(".")
        os.remove("cli.zip")

def check_esp32_port():
    ports = serial.tools.list_ports.comports()
    for p in ports:
        desc = p.description.lower()
        if "cp210" in desc or "ch340" in desc or "usb serial" in desc or "esp32" in desc:
            return p.device
    return None

def main():
    download_cli()
    
    print("\n[*] Updating Arduino Core Index...")
    run_cmd(f".\\{CLI_EXE} core update-index")
    
    print("[*] Installing ESP32 Core...")
    run_cmd(f".\\{CLI_EXE} core install esp32:esp32")
    
    print("[*] Installing NimBLE-Arduino Library...")
    run_cmd(f".\\{CLI_EXE} lib install NimBLE-Arduino")
    
    print("[*] Compiling Firmware...")
    run_cmd(f".\\{CLI_EXE} compile --fqbn esp32:esp32:esp32 firmware\\firmware.ino --build-path build")
    
    port = check_esp32_port()
    if not port:
        print("\n[ERROR] ESP32 not detected. Please plug it in via USB and try again.")
        input("Press Enter to exit...")
        sys.exit(1)
        
    print(f"\n[*] Detected ESP32 on {port}")
    
    print("[*] Checking firmware version...")
    try:
        ser = serial.Serial(port, 921600, timeout=2)
        time.sleep(2) # wait for boot
        out = ser.read(ser.in_waiting or 1000).decode('utf-8', errors='ignore')
        ser.close()
        if FW_VERSION in out:
            print("[✓] Correct firmware already installed! Skipping flash.")
            time.sleep(1)
            start_host(port)
            return
    except:
        pass
        
    print("[*] Flashing Firmware...")
    print("    NOTE: If it hangs at 'Connecting...', hold the BOOT button on the ESP32 for 3 seconds.")
    res = run_cmd(f".\\{CLI_EXE} upload --fqbn esp32:esp32:esp32 --port {port} firmware\\firmware.ino --input-dir build")
    
    start_host(port)

def start_host(port):
    print("\n" + "="*50)
    print("  [✓] Ready. Launching Host Application...")
    print("="*50 + "\n")
    os.environ["NTHBRIDGE_PORT"] = port
    subprocess.run([sys.executable, "host.py"])

if __name__ == "__main__":
    main()
'@

Write-File 'host.py' @'
import os
import sys
import time
import serial
import ctypes
import ctypes.wintypes
import threading
import queue

PORT = os.environ.get("NTHBRIDGE_PORT", "")
BAUD = 921600

# Win32 Constants
WM_INPUT = 0x00FF
RIDEV_INPUTSINK = 0x00000100
RIM_TYPEMOUSE = 0
HWND_MESSAGE = ctypes.wintypes.HWND(-3)
MOUSE_MOVE_RELATIVE = 0
WH_KEYBOARD_LL = 13
LLKHF_UP = 0x80

user32 = ctypes.windll.user32
kernel32 = ctypes.windll.kernel32

class RAWINPUTDEVICE(ctypes.Structure):
    _fields_ = [("usUsagePage", ctypes.c_ushort), ("usUsage", ctypes.c_ushort),
                ("dwFlags", ctypes.c_ulong), ("hwndTarget", ctypes.wintypes.HWND)]

class RAWINPUTHEADER(ctypes.Structure):
    _fields_ = [("dwType", ctypes.c_ulong), ("dwSize", ctypes.c_ulong),
                ("hDevice", ctypes.wintypes.HANDLE), ("wParam", ctypes.wintypes.WPARAM)]

class RAWMOUSE(ctypes.Structure):
    _fields_ = [("usFlags", ctypes.c_ushort), ("usButtonFlags", ctypes.c_ushort),
                ("usButtonData", ctypes.c_ushort), ("ulRawButtons", ctypes.c_ulong),
                ("lLastX", ctypes.c_long), ("lLastY", ctypes.c_long),
                ("ulExtraInformation", ctypes.c_ulong)]

class RAWINPUT(ctypes.Structure):
    _fields_ = [("header", RAWINPUTHEADER), ("mouse", RAWMOUSE)]

class KBDLLHOOKSTRUCT(ctypes.Structure):
    _fields_ = [("vkCode", ctypes.c_ulong), ("scanCode", ctypes.c_ulong),
                ("flags", ctypes.c_ulong), ("time", ctypes.c_ulong), ("dwExtraInfo", ctypes.POINTER(ctypes.c_ulong))]

VK_TO_HID = {
    0x41:0x04, 0x42:0x05, 0x43:0x06, 0x44:0x07, 0x45:0x08, 0x46:0x09, 0x47:0x0A, 0x48:0x0B,
    0x49:0x0C, 0x4A:0x0D, 0x4B:0x0E, 0x4C:0x0F, 0x4D:0x10, 0x4E:0x11, 0x4F:0x12, 0x50:0x13,
    0x51:0x14, 0x52:0x15, 0x53:0x16, 0x54:0x17, 0x55:0x18, 0x56:0x19, 0x57:0x1A, 0x58:0x1B,
    0x59:0x1C, 0x5A:0x1D, 0x31:0x1E, 0x32:0x1F, 0x33:0x20, 0x34:0x21, 0x35:0x22, 0x36:0x23,
    0x37:0x24, 0x38:0x25, 0x39:0x26, 0x30:0x27, 0x0D:0x28, 0x1B:0x29, 0x08:0x2A, 0x09:0x2B,
    0x20:0x2C, 0xBD:0x2D, 0xBB:0x2E, 0xDB:0x2F, 0xDD:0x30, 0xDC:0x31, 0xBA:0x33, 0xDE:0x34,
    0xC0:0x35, 0xBC:0x36, 0xBE:0x37, 0xBF:0x38, 0x14:0x39, 0x70:0x3A, 0x71:0x3B, 0x72:0x3C,
    0x73:0x3D, 0x74:0x3E, 0x75:0x3F, 0x76:0x40, 0x77:0x41, 0x78:0x42, 0x79:0x43, 0x7A:0x44,
    0x7B:0x45, 0x2C:0x46, 0x91:0x47, 0x13:0x48, 0x2D:0x49, 0x24:0x4A, 0x21:0x4B, 0x2E:0x4C,
    0x23:0x4D, 0x22:0x4E, 0x27:0x4F, 0x25:0x50, 0x28:0x51, 0x26:0x52, 0x90:0x53, 0x6F:0x54,
    0x6A:0x55, 0x6D:0x56, 0x6B:0x57, 0x61:0x59, 0x62:0x5A, 0x63:0x5B, 0x64:0x5C, 0x65:0x5D,
    0x66:0x5E, 0x67:0x5F, 0x68:0x60, 0x69:0x61, 0x60:0x62, 0x6E:0x63
}
MOD_BITS = {0xA0:0x02, 0xA1:0x20, 0xA2:0x01, 0xA3:0x10, 0xA4:0x04, 0xA5:0x40, 0x5B:0x08, 0x5C:0x80}

mouse_q = queue.Queue()
pressed_keys = set()
mods = 0
forwarding = True
ser = None

def send_kbd():
    if not ser or not ser.is_open: return
    keys = list(pressed_keys)[:6]
    while len(keys) < 6: keys.append(0)
    pkt = bytes([0xAA, 0x01, 0x08, mods, 0x00] + keys)
    try: ser.write(pkt)
    except: pass

def send_mouse(dx, dy, btns, wheel):
    if not ser or not ser.is_open: return
    dx = max(-127, min(127, dx))
    dy = max(-127, min(127, dy))
    pkt = bytes([0xAA, 0x02, 0x05, btns, dx & 0xFF, dy & 0xFF, wheel & 0xFF, 0x00])
    try: ser.write(pkt)
    except: pass

def raw_input_thread():
    class WndClass(ctypes.Structure):
        _fields_ = [("cbSize", ctypes.c_uint), ("style", ctypes.c_uint), ("lpfnWndProc", ctypes.c_void_p),
                    ("cbClsExtra", ctypes.c_int), ("cbWndExtra", ctypes.c_int), ("hInstance", ctypes.c_void_p),
                    ("hIcon", ctypes.c_void_p), ("hCursor", ctypes.c_void_p), ("hbrBackground", ctypes.c_void_p),
                    ("lpszMenuName", ctypes.c_wchar_p), ("lpszClassName", ctypes.c_wchar_p)]

    def wnd_proc(hwnd, msg, wp, lp):
        if msg == WM_INPUT:
            size = ctypes.c_uint(64)
            buf = ctypes.create_string_buffer(64)
            user32.GetRawInputData(lp, 0x10000003, buf, ctypes.byref(size), ctypes.sizeof(RAWINPUTHEADER))
            raw = ctypes.cast(buf, ctypes.POINTER(RAWINPUT)).contents
            if raw.header.dwType == RIM_TYPEMOUSE:
                if raw.mouse.usFlags == MOUSE_MOVE_RELATIVE:
                    mouse_q.put((raw.mouse.lLastX, raw.mouse.lLastY, raw.mouse.usButtonFlags, raw.mouse.usButtonData))
        return user32.DefWindowProcW(hwnd, msg, wp, lp)

    WNDPROC = ctypes.CFUNCTYPE(ctypes.c_long, ctypes.c_void_p, ctypes.c_uint, ctypes.c_void_p, ctypes.c_void_p)
    wndclass = WndClass()
    wndclass.cbSize = ctypes.sizeof(WndClass)
    wndclass.lpfnWndProc = WNDPROC(wnd_proc)
    wndclass.lpszClassName = "NthBridgeHidden"
    wndclass.hInstance = kernel32.GetModuleHandleW(None)
    user32.RegisterClassW(ctypes.byref(wndclass))
    hwnd = user32.CreateWindowExW(0, "NthBridgeHidden", "NthBridge", 0, 0, 0, 0, 0, HWND_MESSAGE, None, wndclass.hInstance, None)

    rid = RAWINPUTDEVICE(0x01, 0x02, RIDEV_INPUTSINK, hwnd)
    user32.RegisterRawInputDevices(ctypes.byref(rid), 1, ctypes.sizeof(rid))

    msg = ctypes.wintypes.MSG()
    while forwarding:
        user32.GetMessageW(ctypes.byref(msg), None, 0, 0)
        user32.TranslateMessage(ctypes.byref(msg))
        user32.DispatchMessageW(ctypes.byref(msg))

def mouse_loop():
    btns = 0
    while forwarding:
        dx, dy, wheel = 0, 0, 0
        while not mouse_q.empty():
            x, y, b_flags, b_data = mouse_q.get()
            dx += x
            dy += y
            if b_flags & 0x0001: btns |= 0x01
            if b_flags & 0x0002: btns &= ~0x01
            if b_flags & 0x0004: btns |= 0x02
            if b_flags & 0x0008: btns &= ~0x02
            if b_flags & 0x0010: btns |= 0x04
            if b_flags & 0x0020: btns &= ~0x04
            if b_flags & 0x0400: wheel += (ctypes.c_short(b_data).value // 120)
            if b_flags & 0x0800: wheel -= (ctypes.c_short(b_data).value // 120)
        send_mouse(dx, dy, btns, wheel)
        time.sleep(0.008)

def hook_proc(nCode, wParam, lParam):
    global forwarding, mods
    if nCode >= 0 and forwarding:
        kb = ctypes.cast(lParam, ctypes.POINTER(KBDLLHOOKSTRUCT)).contents
        vk = kb.vkCode
        is_up = (kb.flags & LLKHF_UP) != 0
        
        if not is_up and vk == 0x51:
            if (user32.GetAsyncKeyState(0x11) & 0x8000) and (user32.GetAsyncKeyState(0x12) & 0x8000):
                forwarding = False
                print("\n[EMERGENCY STOP] Restoring local control...")
                pressed_keys.clear()
                mods = 0
                send_kbd()
                user32.PostQuitMessage(0)
                return 1

        if vk in MOD_BITS:
            if is_up: mods &= ~MOD_BITS[vk]
            else: mods |= MOD_BITS[vk]
            send_kbd()
            return 1
        elif vk in VK_TO_HID:
            if is_up: pressed_keys.discard(VK_TO_HID[vk])
            else: pressed_keys.add(VK_TO_HID[vk])
            send_kbd()
            return 1
    return user32.CallNextHookEx(None, nCode, wParam, lParam)

def main():
    global ser
    print(f"Connecting to ESP32 on {PORT}...")
    try:
        ser = serial.Serial(PORT, BAUD, timeout=0.1)
        time.sleep(2)
    except Exception as e:
        print(f"Failed to open serial port: {e}")
        return

    threading.Thread(target=raw_input_thread, daemon=True).start()
    threading.Thread(target=mouse_loop, daemon=True).start()
    
    HOOKPROC = ctypes.CFUNCTYPE(ctypes.c_long, ctypes.c_int, ctypes.c_void_p, ctypes.c_void_p)
    hook = user32.SetWindowsHookExW(WH_KEYBOARD_LL, HOOKPROC(hook_proc), kernel32.GetModuleHandleW(None), 0)
    
    print("[✓] Forwarding Active. Press Ctrl + Alt + Q to stop.")
    msg = ctypes.wintypes.MSG()
    while forwarding:
        user32.GetMessageW(ctypes.byref(msg), None, 0, 0)
        
    user32.UnhookWindowsHookEx(hook)
    print("Exiting.")

if __name__ == "__main__":
    main()
'@

Write-File 'firmware\firmware.ino' @'
#include <NimBLEDevice.h>
#include <NimBLEHIDDevice.h>
#include <HIDTypes.h>

#define FIRMWARE_VERSION "NTHBRIDGE_FW_V2"

NimBLEHIDDevice* hid;
NimBLECharacteristic* inputKbd;
NimBLECharacteristic* inputMouse;
bool connected = false;

const uint8_t reportMap[] = {
    0x05, 0x01, 0x09, 0x06, 0xA1, 0x01, 0x85, 0x01, 
    0x05, 0x07, 0x19, 0xE0, 0x29, 0xE7, 0x15, 0x00, 0x25, 0x01, 0x75, 0x01, 0x95, 0x08, 0x81, 0x02,
    0x95, 0x01, 0x75, 0x08, 0x81, 0x01, 0x95, 0x06, 0x75, 0x08, 0x15, 0x00, 0x25, 0x65, 0x05, 0x07,
    0x19, 0x00, 0x29, 0x65, 0x81, 0x00, 0xC0,
    0x05, 0x01, 0x09, 0x02, 0xA1, 0x01, 0x85, 0x02, 0x09, 0x01, 0xA1, 0x00,
    0x05, 0x09, 0x19, 0x01, 0x29, 0x05, 0x15, 0x00, 0x25, 0x01, 0x95, 0x05, 0x75, 0x01, 0x81, 0x02,
    0x95, 0x01, 0x75, 0x03, 0x81, 0x01, 0x05, 0x01, 0x09, 0x30, 0x09, 0x31, 0x15, 0x81, 0x25, 0x7F,
    0x75, 0x08, 0x95, 0x02, 0x81, 0x06, 0x09, 0x38, 0x15, 0x81, 0x25, 0x7F, 0x75, 0x08, 0x95, 0x01,
    0x81, 0x06, 0xC0, 0xC0
};

class ServerCallbacks : public NimBLEServerCallbacks {
    void onConnect(NimBLEServer* pServer) { connected = true; Serial.println("CONNECTED"); }
    void onDisconnect(NimBLEServer* pServer) { 
        connected = false; 
        Serial.println("DISCONNECTED");
        NimBLEDevice::startAdvertising(); 
    }
};

void setup() {
    Serial.begin(921600);
    Serial.println(FIRMWARE_VERSION);
    
    NimBLEDevice::init("NthBridge");
    NimBLEServer* pServer = NimBLEDevice::createServer();
    pServer->setCallbacks(new ServerCallbacks());

    hid = new NimBLEHIDDevice(pServer);
    hid->setReportMap((uint8_t*)reportMap, sizeof(reportMap));
    hid->setManufacturer("NthBridge");
    
    inputKbd = hid->getInputReport(1);
    inputMouse = hid->getInputReport(2);
    
    hid->startServices();
    
    NimBLEAdvertising* pAdvertising = NimBLEDevice::getAdvertising();
    pAdvertising->addServiceUUID(hid->getHidService()->getUUID());
    pAdvertising->setAppearance(0x03C1);
    pAdvertising->setScanResponse(true);
    NimBLEDevice::startAdvertising();
}

uint8_t buf[32];

void loop() {
    if (Serial.available() >= 3) {
        if (Serial.peek() == 0xAA) {
            Serial.read();
            uint8_t type = Serial.read();
            uint8_t len = Serial.read();
            if (len > 0 && len <= 20 && Serial.available() >= len) {
                Serial.readBytes(buf, len);
                if (connected) {
                    if (type == 0x01) { inputKbd->setValue(buf, len); inputKbd->notify(); }
                    else if (type == 0x02) { inputMouse->setValue(buf, len); inputMouse->notify(); }
                }
            }
        } else {
            Serial.read();
        }
    }
    delay(1);
}
'@

Write-Host ""
Write-Host "Project generated successfully at $root" -ForegroundColor Green
$zip = Join-Path $base 'NthBridge_Auto.zip'
if (Test-Path $zip) { Remove-Item $zip -Force }
Compress-Archive -Path (Join-Path $root '*') -DestinationPath $zip
Write-Host "ZIP created at: $zip" -ForegroundColor Green
