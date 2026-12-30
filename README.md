# پشت در | Decision Story Engine

موتور آفلاین اندروید برای بازی‌های داستانی تصویری با گفت‌وگوی فارسی، تصمیم، سرنخ و پایان‌های متفاوت. هر بازی یک بستهٔ دادهٔ مستقل است و موتور، کدی از بسته اجرا نمی‌کند.

این مخزن فقط کد و دو داستان ساختگی دارد. داستان واقعی اینجا نیست و نباید باشد.

## ساختار

| مسیر | محتوا |
|---|---|
| `packages/story_engine` | موتور و validator، ‏Dart خالص |
| `packages/story_player` | رابط RTL و پوستهٔ قابل تعویض، Flutter |
| `apps/prototype` | برنامهٔ نمونهٔ اندروید و بسته‌های ساختگی |
| `docs` | [قرارداد داده](docs/data-contract.md)، [معماری تهدید](docs/threat-model.md)، [نقشهٔ راه](docs/roadmap.md)، [ثبت آزمون](docs/test-record.md) و [ADRها](docs/adr) |
| `tool/check_public.py` | جلوگیری از ورود محتوای خصوصی |

## اجرا

نیازمندی: Flutter 3.50.4 و برای ساخت APK، ‏Android SDK و JDK 21.

```sh
# موتور
cd packages/story_engine
dart pub get
dart analyze --fatal-infos
dart test
dart run story_engine:validate ../../apps/prototype/assets/packs/sample_package

# رابط
cd ../story_player
flutter pub get && flutter analyze && flutter test

# برنامه
cd ../../apps/prototype
flutter pub get && flutter analyze && flutter test
flutter build apk --release --target-platform android-arm,android-arm64
```

پیش از هر push، از ریشهٔ مخزن:

```sh
python3 tool/check_public.py
```

## بازی تازه

برای ساخت بازی دیگری با بستهٔ خودتان، بیرون از این مخزن: [docs/new-game.md](docs/new-game.md).

## مجوز

هنوز مجوزی انتخاب نشده است. تا تصمیم مالک، همهٔ حقوق محفوظ است؛ دیده شدن کد اجازهٔ استفاده یا بازنشر نمی‌دهد.
