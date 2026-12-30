# ثبت آزمون، ۲۰۲۶-۱۲-۳۰

commit ساخته و آزموده‌شده: `dfa72b0edeaec5983c89798bec46b3b5a79f3807`، ‏Flutter 3.50.4 / Dart 3.14.4.
همهٔ آزمون‌ها را Claude Opus 5.6 در محیط توسعه اجرا کرده است. این سند جای بازبینی مستقل Dot را نمی‌گیرد.

| آزمون | نتیجه |
|---|---|
| `dart test` در `story_engine` | ۷۹ از ۷۹ |
| `flutter test` در `story_player` (‏۳۲۰dp، متن ۱۳۰٪ و ۲۰۰٪، semantics، تضاد رنگ) | ۳۰ از ۳۰ |
| `flutter test` در `apps/prototype` | ۳ از ۳ |
| `analyze` هر سه بخش | بدون هشدار |
| `validate` بستهٔ sample_package | معتبر، ۱۵۰ حالت، ۴ پایان |
| `validate` بستهٔ sample_tea | معتبر، ۵ حالت، ۲ پایان |
| guard محتوای خصوصی و خودآزمون آن | موفق |
| حجم APK انتشار، armeabi-v7a و arm64-v8a با هم | 14697052 بایت |
| SHA-256 همان APK | `914fa91f3ec3b14b9393c629b9663d1e255f8ef92acff6810d52dd4dbf101444` |
| مجوز INTERNET در APK | ندارد |

## emulator

نسخهٔ x86_64 همین commit، صفحهٔ ۳۲۰dp، متن ۱۳۰٪، رم ۲ گیگابایت، بدون شتاب سخت‌افزاری. جزئیات بازی کامل روی commit `75c7d4f` اجرا شد و پس از دو اصلاح ظاهری، نصب، هر دو بسته و هر دو پوسته روی commit بالا دوباره اجرا شدند.

| | API 24 | API 27 |
|---|---|---|
| نصب و اجرا | موفق | موفق |
| بازی تا پایان | موفق | موفق |
| بستن اجباری وسط بازی و ادامه از همان صفحه | یکسان | یکسان |
| گزینهٔ قفل، دفترچه، وضعیت رابطه | موفق | موفق |
| crash یا خطای Flutter در logcat | ۰ | ۰ |

## آزموده نشده

- APK نسخهٔ ARM روی هیچ دستگاهی اجرا نشده؛ emulator فقط x86_64 بود.
- گوشی واقعی، گوشی واقعی ۲ گیگابایتی و TalkBack روشن. فقط درخت دسترس‌پذیری خوانده شده است.
- workflow مخزن هرگز روی GitHub اجرا نشده است.

## شناسایی یک APK

از commitهای بعد از `efb0dd2`، شناسهٔ کامل commit داخل خود APK است. پسوند `-dirty` یعنی هنگام ساخت، فایل ثبت‌نشده‌ای هم تغییر کرده بود.

```sh
aapt2 dump xmltree --file AndroidManifest.xml app-release.apk | grep -A1 dse.sourceCommit
apksigner verify --print-certs app-release.apk
```

APKهای قدیمی‌تر این مقدار را ندارند.
