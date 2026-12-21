# توقيع نسخة Release

نسخة الـ debug موقّعة بمفتاح تجريبي ولا تصلح للنشر. للنشر (Google Play أو توزيع مباشر) أنشئ مفتاحك **مرة واحدة** واحتفظ به: ضياعه يعني استحالة تحديث التطبيق لنفس المستخدمين.

## 1) إنشاء المفتاح (على جهازك، وليس في المستودع)
```bash
keytool -genkeypair -v -storetype PKCS12 -keystore fortress-release.keystore \
  -alias fortress -keyalg RSA -keysize 2048 -validity 10000
```
احفظ كلمة المرور في مدير كلمات مرور، وخذ نسخة احتياطية من الملف في مكانين آمنين. **لا ترفعه إلى Git** (`.gitignore` يمنع `*.keystore`).

## 2) إضافة الأسرار في GitHub
المستودع ← Settings ← Secrets and variables ← Actions ← New repository secret:
| السر | القيمة |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | ناتج `base64 -w0 fortress-release.keystore` |
| `ANDROID_KEY_ALIAS` | `fortress` |
| `ANDROID_KEYSTORE_PASSWORD` | كلمة المرور (نفسها للمخزن والمفتاح لأن PKCS12 يوحّدهما) |

## 3) البناء
- وسم إصدار: `git tag v1.0.0 && git push --tags`، أو Actions ← Android APK ← Run workflow ← `release = true`.
- الناتج Artifact باسم `TheStrongestFortress-release-apk`. الـ workflow يرفض الإنتاج إن كان الموقّع هو مفتاح الـ debug.
- قبل كل إصدار ارفع `version/code` (عدد صحيح يزيد دائماً) و`version/name` في `export_presets.cfg`.

## 4) البناء المحلي (اختياري)
```bash
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH=/path/fortress-release.keystore
export GODOT_ANDROID_KEYSTORE_RELEASE_USER=fortress
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD='***'
godot --headless --path . --export-release "Android" build/android/TheStrongestFortress-release.apk
```

## 5) Google Play
Play يشترط ملف **AAB** لا APK: غيّر في الـ preset `gradle_build/use_gradle_build=true` و`gradle_build/export_format=1`، وثبّت قالب Android (Project → Install Android Build Template) ثم صدّر بنفس الأسرار. فعّل Play App Signing وارفع مفتاح الرفع (upload key) هذا.
