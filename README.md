# Voicer (macOS Offline Speech-to-Text with Telegram TinyASR)

یک ابزار سبک و کاملاً آفلاین برای macOS جهت تبدیل زنده گفتار **فارسی و انگلیسی** به متن با استفاده از مدل اوپن‌سورس **TinyASR** تلگرام.

## امکانات
- **کاملاً آفلاین و سریع** روی CPU مک (با مصرف ~45MB رم و پردازش موازی روی هسته‌های Performance).
- **شورت‌کات سراسری `Z + Space`** (قابل تغییر از منوی نوار بالا به `⌥ Option + Space`، `⌥ Option + Z` یا `⌃ Control + Space`).
- **پاپ‌آپ شناور و قابل ویرایش**: هم‌زمان با صحبت کردن متن زنده نوشته می‌شود؛ می‌توانید ویرایش کنید و با زدن `Enter` متن به‌صورت خودکار در اینپوت فعال (با حفظ محتوای کلیپ‌بورد) درج می‌شود.
- **پشتیبانی از هر دو حالت زبان**:
  - `Auto`: تشخیص خودکار فارسی/انگلیسی با `tinylid` + Silero VAD
  - `فارسی`: مدل اختصاصی فارسی (`fa.tzf`)
  - `EN`: مدل انگلیسی (`en-fa.tzf`)

## ساختار پروژه (آماده برای توسعه iOS و Android)
- `vendor/tinyasr`: هسته Rust/C کتابخانه TinyASR (مشترک بین macOS، iOS و Android)
- `Sources/CTinyASR`: پل ارتباطی C و GCD
- `Sources/Voicer/Engine`: موتور ASR و ضبط صدای 16kHz (بدون وابستگی به AppKit، قابل استفاده در iOS)
- `Sources/Voicer/System`: شورت‌کات سراسری، درج در اینپوت و مدیریت مجوزهای macOS
- `Sources/Voicer/UI`: پاپ‌آپ شناور SwiftUI

## بیلد مجدد
```bash
./scripts/build_tinyasr.sh
./scripts/download_models.sh
./scripts/bundle_app.sh
open build/Voicer.app
```
