# Voicer — Offline Speech-to-Text for macOS & Windows (Telegram TinyASR)

یک ابزار سبک و کاملاً آفلاین برای **macOS** و **Windows** جهت تبدیل زنده گفتار **فارسی و انگلیسی** به متن با استفاده از مدل اوپن‌سورس **TinyASR** تلگرام.

## امکانات
- **کاملاً آفلاین و سبک** روی CPU (در حالت پس‌زمینه `0.0%` CPU).
- **شورت‌کات سراسری `Z + Space`** (قابل تغییر از منوی نوار بالا / System Tray به `Option/Alt + Space`، `Option/Alt + Z` یا `Ctrl + Space`).
- **پاپ‌آپ شناور AI با استایل شیشه‌ای (سبز زمردی، سدری تیره و آبی نیلی)**: متن زنده در کادر قابل ویرایش نوشته می‌شود و با `Enter` در اینپوت فعال (با حفظ محتوای کلیپ‌بورد) درج می‌گردد.
- **پشتیبانی از هر دو حالت زبان**:
  - `Auto`: تشخیص خودکار فارسی/انگلیسی با `tinylid` + Silero VAD
  - `فارسی`: مدل اختصاصی فارسی (`fa.tzf`)
  - `EN`: مدل انگلیسی (`en-fa.tzf`)
- **فرمان‌های صوتی (Voice Commands)** (قابل خاموش/روشن کردن با آیکون `✨`):
  - `بفرست` / `ارسال کن` / `تأیید کن` / `send it` ← تأیید و درج در اینپوت
  - `پاک کن` / `همه رو پاک کن` / `clear all` ← پاک کردن کل متن
  - `کلمه آخر رو پاک کن` / `برگرد` / `undo` ← حذف کلمه آخر
  - `خط جدید` / `برو خط بعد` / `new line` ← رفتن به خط جدید
  - `لغو کن` / `ببند` / `cancel` ← بستن پنجره بدون درج

---

## بیلد روی macOS
```bash
./scripts/build_tinyasr.sh
./scripts/download_models.sh
./scripts/bundle_app.sh
open build/Voicer.app
```

## بیلد روی Windows (یا دانلود مستقیم از GitHub Actions)
- **دانلود آماده:** در تب **Actions** همین ریپازیتوری، آخرین اجرای ورک‌فلو `Build Windows Voicer` فایل آماده `Voicer-Windows-x64.zip` (شامل `Voicer.exe` و مدل‌ها) را می‌سازد.
- **بیلد محلی روی ویندوز** (نیاز به Rust و Git):
```powershell
.\scripts\build_windows.ps1
```
خروجی آماده در `dist\Voicer-Windows\Voicer.exe` قرار می‌گیرد.

---

## ساختار پروژه (آماده برای توسعه iOS و Android)
- `Sources/Voicer` + `Sources/CTinyASR`: اپلیکیشن نیتیو macOS (Swift + SwiftUI + C API)
- `windows/`: اپلیکیشن ویندوز (Rust + Tauri v2 + Win32 Global Hook + TinyASR)
- `scripts/`: اسکریپت‌های بیلد خودکار برای macOS و Windows
- `.github/workflows/build-windows.yml`: بیلد خودکار نسخه ویندوز روی GitHub Actions
