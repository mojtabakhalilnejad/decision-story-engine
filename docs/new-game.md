# ساخت بازی تازه با همین موتور

هر بازی پوشه و repo خودش را دارد و موتور را از یک commit ثابت می‌گیرد. داستان منتشرنشده بیرون از این مخزن می‌ماند.

```sh
python3 tool/new_game.py --name corner_shop --title "مغازهٔ سر کوچه" \
  --app-id ir.example.corner_shop --pack ~/stories/my_pack \
  --engine-ref <شناسهٔ کامل commit> --out ~/games/corner_shop
```

پیش از ساخت، بسته را با `dart run story_engine:validate` بیازمایید. سپس در پوشهٔ بازی:

```sh
flutter pub get && flutter test && flutter build apk --release --target-platform android-arm,android-arm64
```

- ابزار، مقصد داخل این مخزن را نمی‌پذیرد.
- اگر برای بازی repo می‌سازید، تا زمان انتشار خصوصی باشد و لاگ CI آن هم عمومی نباشد؛ خطای validator شناسهٔ صحنه‌ها را نشان می‌دهد.
- آیکون همان آیکون نمونه است و امضا debug است؛ هر دو پیش از انتشار باید عوض شوند.
- ظاهر بازی را با یک `StorySkin` تازه در `lib/src/app.dart` عوض کنید.
