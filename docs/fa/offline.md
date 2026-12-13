# نصب از روی فایل محلی در شبکهٔ محدود

باز شدن صفحهٔ GitHub یا نتیجهٔ Speedtest ثابت نمی‌کند فایل Release روی VPS دانلود می‌شود. برای تشخیص، نشانی یکی از Assetهای واقعی را به ابزار بده:

    bash scripts/doctor.sh --asset 'HTTPS_ASSET_URL'

اول با manifest.json و بعد با یک فایل حجیم‌تر آزمایش کن.

۱. اسکریپت نصب را از یک **Commit کامل و بازبینی‌شده** بردار، نه از یک شاخهٔ قابل تغییر که مستقیم با sudo اجرا شود.
۲. روی رایانهٔ متصل از [Releases](https://github.com/mohammadhejazirad/iran-vps-packages/releases) پوشهٔ جداگانه برای **یک** Tag بساز و همهٔ فایل‌های آن را بگیر:

    gh release download "$TAG" --repo mohammadhejazirad/iran-vps-packages --dir "$BUNDLE"

۳. داخل پوشه sha256sum --strict -c SHA256SUMS را اجرا کن. این فقط بررسی سالم‌ماندن انتقال است. منشأ را جداگانه بررسی کن: Docker با هش‌های فهرست امضاشدهٔ رسمی APT، PHP با امضای PHP.net و Composer با gh attestation verify composer.phar --repo composer/composer یا هش مستقل Composer.org. اگر می‌خواهی خود فهرست روی VPS هم ثابت باشد، خروجی sha256sum SHA256SUMS را از مسیری مطمئن و جدا از فایل‌ها نگه دار.
۴. پوشهٔ آماده و اسکریپت بازبینی‌شده را با SSH به مسیر خصوصی روی VPS منتقل کن. کلید میزبان SSH را بررسی کن.

## نصب روی Ubuntu 24.04

    sudo IVPS_SHA256SUMS_DIGEST=YOUR_VERIFIED_64_HEX bash ./docker.sh --from-dir /path/to/docker-bundle
    sudo PHP_MINOR=8.4 IVPS_SHA256SUMS_DIGEST=YOUR_VERIFIED_64_HEX bash ./php.sh --from-dir /path/to/php-bundle
    sudo COMPOSER_CHANNEL=stable IVPS_SHA256SUMS_DIGEST=YOUR_VERIFIED_64_HEX bash ./composer.sh --from-dir /path/to/composer-bundle

هش نمونه را جایگزین کن و PHP minor یا کانال Composer را مطابق manifest تعیین کن. نصب‌کنندهٔ PHP امضای بالادستی را دوباره بررسی می‌کند. در حالت محلی هیچ تماسی با API/CDN گیت‌هاب لازم نیست؛ وابستگی‌های Docker و PHP همچنان ممکن است از APT عادی Ubuntu دریافت شوند. نصب کاملاً آفلاین به مجموعهٔ مستقل و بررسی‌شدهٔ تمام وابستگی‌ها نیاز دارد. ایمیج Docker و بسته‌های پروژهٔ Composer هم جدا هستند.
