# ⏰ Time Lock (Date & Time Fixer)

An elegant, premium Android utility built in Flutter that temporarily enables network-synchronized automatic time mode (allowing security tools like Google Authenticator to generate correct 2FA codes) and then automatically switches back to manual mode with the time shifted 1 hour back (reversing the DST offset for users in regions where DST has been officially abolished but their devices are outdated and unsupported).

---

## 🔍 The Problem & The Solution

In countries like **Iran (IRST)**, Daylight Saving Time (DST) has been officially and permanently abolished. However, outdated Android devices that do not receive system updates still automatically switch to DST (+04:30) between March and September. 

* **The Conflict**: To correct this, users must disable automatic time synchronization and manually set their system clocks 1 hour back. Doing this causes the system's Universal Time (UTC) to drift by exactly 1 hour, which instantly **breaks time-based 2FA applications like Google Authenticator**.
* **The Solution**: **Time Lock** provides a seamless, high-fidelity experience:
  1. Activates network-synchronized time (`AUTO_TIME`), shifting the display time ahead by 1 hour but syncing UTC time perfectly.
  2. Initiates a highly visual **5-minute countdown** (using an Android Foreground Service so it stays alive when minimized).
  3. Gives you time to copy your authenticator codes and login.
  4. Automatically disables network sync when the timer expires, shifting the manual clock **1 hour back** (via Root) or prompting you to do so (via ADB).

---

## 🛠️ System Architecture

The application is structured into three clean, sandboxed layers:

```
┌─────────────────────────────────────────────────────────┐
│                    Flutter Dart Layer                   │
│           (Dashboard UI & MethodChannel Client)         │
└────────────────────────────┬────────────────────────────┘
                             │ (Method Channel Callbacks)
┌────────────────────────────▼────────────────────────────┐
│                   Android Kotlin Layer                  │
│     (MainActivity Handler & Foreground Timer Service)   │
└────────────────────────────┬────────────────────────────┘
                             │ (Root / Secure API)
┌────────────────────────────▼────────────────────────────┐
│                    System Clock Layer                   │
│       (Global Settings & System Clock Calibration)       │
└─────────────────────────────────────────────────────────┘
```

1. **Dashboard UI (`lib/main.dart`)**: A highly polished, material glassmorphic dark theme. Features an animated countdown ring, state control buttons, configuration logs, and direct clipboard setup tools.
2. **Foreground Service (`TimeFixerService.kt`)**: Runs a robust background timer with a persistent, rich notification displaying countdown progress and direct quick-action buttons (*Revert Now*, *Open Settings*).
3. **Hardware Clock Manager (`MainActivity.kt`)**: Houses the native hooks that check root status, verify permissions, toggle global automatic time APIs, and execute superuser console clock calibrations.

---

## 🚀 Setup & Installation

### Prerequisite: Configure Android SDK
Ensure Flutter can find your local Android SDK by configuring it in your terminal:
```bash
flutter config --android-sdk "/path/to/your/android/sdk"
```

### Build & Deploy
Connect your Android phone via USB (with USB Debugging enabled) and run:
```bash
flutter run
```

---

## 🔑 Permissions Configuration (One-time Setup)

### Option A: Non-Rooted Devices (ADB Mode)
If your device is not rooted, you must grant the app permission to modify system settings once via ADB:
1. Launch the app on your phone.
2. Tap the **Copy Command** button inside the **ADB Mode** setup panel.
3. Connect your phone to your PC and paste the command in your command line:
   ```bash
   adb shell pm grant com.example.date_fixer android.permission.WRITE_SECURE_SETTINGS
   ```
4. The status badge in the app will instantly turn green (**Granted**).

*Note: In ADB mode, upon timer completion, the app will automatically turn off automatic time and redirect you directly to the system Date & Time screen where you can quickly roll the clock 1 hour back.*

### Option B: Rooted Devices (Root Mode)
1. Toggle to the **Root Mode** tab on the main dashboard.
2. Tap the primary **Sync via Root** button.
3. Approve the superuser permissions request from your root manager (e.g. Magisk or KernelSU).
4. The entire process (syncing, timing, reverting, and manually rolling the hardware clock 1 hour back) operates **100% automatically**!

---

## 📱 User Workflow
1. Open **Time Lock** and tap **Sync Clock**.
2. Switch to **Google Authenticator** to copy your required 2FA codes.
3. After copying, return to **Time Lock** and tap **Revert Now**, or let the 5-minute timer expire to let the app calibrate the clock for you.
