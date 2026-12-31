# Voicer — تایپ صوتی آفلاین فارسی و انگلیسی برای مک و ویندوز

<p align="center">
  <img src="docs/preview.png" alt="Voicer macOS & Windows Offline Speech-to-Text Preview" width="760" />
</p>

با **Voicer** در هر برنامه‌ای که باشی (تلگرام، مرورگر، ورد، VS Code و...) کافی است شورت‌کات **`Z + Space`** را بزنی، فارسی یا انگلیسی صحبت کنی، متن را ببینی و با **`Enter`** (یا گفتن **«بفرست»**) مستقیم داخل همان کادر درجش کنی!

* **کاملاً رایگان و آفلاین** (بدون نیاز به اینترنت یا VPN، با موتور اوپن‌سورس **TinyASR** تلگرام)
* **فوق‌العاده سبک** (`0%` مصرف CPU در حالت پس‌زمینه)
* **تشخیص خودکار فارسی و انگلیسی** (`Auto`) + انتخاب دستی (`فارسی` / `EN`)
* **فرمان‌های صوتی هوشمند:** `بفرست` · `پاک کن` · `کلمه آخر رو پاک کن` · `خط جدید` · `لغو کن`

---

## دانلود نسخه نصبی آماده (بدون نیاز به کدنویسی)

فقط نسخه سیستم‌عامل خودت را دانلود و نصب کن (تمام مدل‌های آفلاین فارسی و انگلیسی داخل فایل نصبی قرار دارند):

| سیستم‌عامل | لینک دانلود مستقیم | توضیحات |
| :--- | :--- | :--- |
| **macOS (Apple Silicon — M1/M2/M3/M4)** | [دانلود Voicer-macOS-arm64.dmg](https://github.com/shayan1998/voicer/releases/latest/download/Voicer-macOS-arm64.dmg) | فایل `.dmg` را باز کن و `Voicer` را داخل پوشه `Applications` بکش |
| **Windows (64-bit — نصبی)** | [دانلود Voicer-Windows-x64-setup.exe](https://github.com/shayan1998/voicer/releases/latest/download/Voicer-Windows-x64-setup.exe) | اجرا کن و Next بزن تا نصب شود |
| **Windows (64-bit — پرتابل)** | [دانلود Voicer-Windows-x64-portable.zip](https://github.com/shayan1998/voicer/releases/latest/download/Voicer-Windows-x64-portable.zip) | بدون نیاز به نصب؛ اکسترکت کن و `Voicer.exe` را باز کن |

> صفحه تمام نسخه‌ها: [GitHub Releases](https://github.com/shayan1998/voicer/releases/latest)

---

### راهنمای سریع نصب و استفاده

#### روی مک (macOS):
1. فایل `Voicer-macOS-arm64.dmg` را باز کن و آیکون `Voicer` را به داخل `Applications` بکش.
2. دفعه اول برای باز کردن برنامه، روی `Voicer` **راست‌کلیک → Open** بزن (یا در `System Settings → Privacy & Security` گزینه `Open Anyway` را بزن).
3. یک‌بار دسترسی **Microphone** و **Accessibility** را فعال کن تا شورت‌کات `Z + Space` و درج خودکار متن کار کند.

#### روی ویندوز (Windows):
1. فایل `Voicer-Windows-x64-setup.exe` را اجرا و نصب کن (اگر Windows SmartScreen پیام داد: `More info → Run anyway`).
2. برنامه در نوار کنار ساعت (System Tray) اجرا می‌شود.

#### نحوه کار:
* در هر کادر متنی، **`Z` را نگه دار و `Space` را بزن** (`Z + Space`). *(از منوی برنامه می‌توانی شورت‌کات را به `Option/Alt + Space`، `Option/Alt + Z` یا `Ctrl + Space` تغییر دهی.)*
* صحبت کن تا متن زنده نوشته شود.
* با **`Enter`** (یا گفتن **«بفرست»**) متن در کادر فعال درج می‌شود. (`Shift + Enter` برای خط جدید، `Esc` یا **«لغو کن»** برای بستن.)

---

<details>
<summary>برای توسعه‌دهندگان (بیلد از سورس کد)</summary>

### بیلد روی macOS
```bash
./scripts/build_tinyasr.sh
./scripts/download_models.sh
./scripts/bundle_app.sh
./scripts/create_dmg.sh
```

### بیلد روی Windows
```powershell
.\scripts\build_windows.ps1
```

### ساختار پروژه
- `Sources/Voicer` + `Sources/CTinyASR`: اپلیکیشن نیتیو macOS (Swift + SwiftUI + TinyASR C API)
- `windows/`: اپلیکیشن ویندوز (Rust + Tauri v2 + Win32 Hook + TinyASR)
- `.github/workflows/release.yml`: بیلد و انتشار خودکار نسخه‌های نصبی در GitHub Releases

</details>
