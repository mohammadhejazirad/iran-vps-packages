# آموزش نصب روی VPS ایران

اگر می‌خواهی نصب معمولی را انجام بدهی، از [دستورهای تک‌خطی README](../../README.md#نصب-مستقیم-با-یک-دستور) شروع کن. این صفحه برای انتخاب نسخه، بررسی نتیجه و رفع مشکل است.

## ۱. پیش از نصب

با `ssh USER@SERVER` وصل شو؛ اگر پورت متفاوتی داری، `ssh -p PORT USER@SERVER` را بزن. برای آشنایی با محیط فعلی این دستورها بدون تغییر روی سرور اجرا می‌شوند:

```bash
cat /etc/os-release
dpkg --print-architecture
df -h /
free -h
```

- PHP و Docker این میرور به **Ubuntu 24.04 amd64** نیاز دارند. Composer به Ubuntu 24.04 و PHP CLI نیاز دارد؛ اگر CLI پیدا نشود، دستور یک‌خطی آن را از Ubuntu نصب می‌کند.
- برای بسته‌های Nginx، MySQL، PostgreSQL، Redis، Git و Certbot از مخزن APT تنظیم‌شدهٔ Ubuntu استفاده می‌شود. نصب‌کننده هیچ PPA اضافه نمی‌کند.
- اتصال اینترنت باید هم برای APT و هم برای GitHub/CDN کار کند. دسترسی با sudo لازم است. رنگ سبز CI به‌تنهایی دلیل پشتیبانی از شبکهٔ VPS تو نیست.
- روی سرور فعال اول بکاپ بگیر. کامپایل PHP ممکن است چند گیگابایت فضا و زمان قابل‌توجه بخواهد. اگر برنامه همین حالا با PHP-FPM کار می‌کند، نصب یا ارتقای runtime را جدا از انتشار کد برنامه آزمایش کن.

## ۲. اجرای دستور

در README نام برنامه را پیدا کن و خط همان برنامه را یک‌جا در ترمینال SSH اجرا کن. خروجی سه مرحله دارد: پیش‌نیازها، اعتبارسنجی نصب‌کننده و نصب. اگر پیش‌نیازها حاضر باشند، مرحلهٔ اول کاری نمی‌کند. اگر حسابت root نیست ممکن است برای sudo رمز بخواهد. در پایان باید پیام موفقیت ببینی؛ اگر قبلاً پیغام خطا آمده، صرف باز شدن صفحهٔ GitHub یا دانلود اسکریپت به معنی نصب نیست.

برای کار پیشرفته می‌توانی کل مخزن را در ماشین متصل بگیری، Commit تأییدشده را checkout و پوشهٔ scripts را به سرور منتقل کنی. نمونه‌ها از داخل همان نسخهٔ مخزن‌اند:

```bash
# Docker: فقط در صورت نیاز به نصب یک Release مشخص
sudo RELEASE_TAG=YOUR_REVIEWED_DOCKER_TAG bash scripts/install/docker.sh

# PHP: نسخهٔ دقیق باید در Releases موجود باشد
sudo PHP_MINOR=8.4 PHP_VERSION=YOUR_REVIEWED_PHP_VERSION bash scripts/install/php.sh

# Composer: برای PHP پروژه، مسیر مطلق همان نسخه را مشخص کن
sudo COMPOSER_CHANNEL=stable COMPOSER_PHP_BIN=/opt/iran-vps/php/8.4/current/bin/php bash scripts/install/composer.sh
```

در نمونه‌های نسخهٔ دقیق، مقدار نمونه را با Tag یا شمارهٔ موجود در [Releases](https://github.com/mohammadhejazirad/iran-vps-packages/releases) جایگزین کن. اسکریپت‌های تخصصی را وقتی مستقیم اجرا کن که پیش‌نیازها حاضر باشند؛ در غیر این صورت از دستور تک‌خطی استفاده کن.

## ۳. بررسی نتیجه برای هر برنامه

**Docker:**

```bash
sudo systemctl is-active docker
sudo docker version
sudo docker compose version
sudo docker buildx version
```

این چهار دستور از Docker Hub ایمیج نمی‌گیرند. اگر Docker قدیمی از نصب دیگری فعال است و APT تعارض نشان می‌دهد، داده‌ها و کانفیگ را بکاپ بگیر و علت تعارض را پیدا کن. نصب‌کننده بستهٔ موجود را با اجبار حذف نمی‌کند و کاربر را خودکار عضو گروه docker نمی‌کند.

**PHP و PHP-FPM، نمونهٔ ۸٫۴:**

```bash
/opt/iran-vps/php/8.4/current/bin/php -v
/opt/iran-vps/php/8.4/current/bin/php -m
systemctl is-active ivps-php84
sudo journalctl -u ivps-php84 -n 50 --no-pager
```

سوکت‌های پیش‌فرض به‌ترتیب `/run/ivps-php83/fpm.sock`، `/run/ivps-php84/fpm.sock` و `/run/ivps-php85/fpm.sock` هستند. Nginx را به سوکت صحیح وصل کن. Horizon و Scheduler هم باید با PHP CLI همان پروژه اجرا شوند. این ابزار Nginx، سایت Laravel، دیتابیس، Redis یا سرویس Horizon را برایت تنظیم نمی‌کند. اگر FPM را قبلاً با سوکت دیگری تنظیم کرده‌ای، هنگام اجرای مستقیم نصب‌کننده مقدار `PHP_FPM_SOCKET` را مشخص کن. ارتقای واقعی FPM روی سوکت فعال ممکن است وقفهٔ کوتاه داشته باشد؛ ادعای بدون قطعی ندارد.

**Composer:**

```bash
command -v composer
composer --no-ansi --version
/opt/iran-vps/php/8.4/current/bin/php /opt/iran-vps/composer/current/composer.phar --version
```

برای پروژهٔ Laravel جدید معمولاً Stable مناسب است. نصب‌کننده فایل مدیریت‌نشدهٔ موجود در `/usr/local/bin/composer` را بازنویسی نمی‌کند. Composer برای نصب وابستگی‌های برنامه ممکن است به Packagist و گیت‌هاب نیاز داشته باشد؛ اجرای معمول برنامه را با کاربر عادی انجام بده، نه sudo.

**بسته‌های APT:** به عنوان نمونه `nginx -v`، `mysql --version` یا `redis-server --version` را بزن. انتخاب نسخه تابع APT توست. بعد از نصب، احراز هویت، bind address، فایروال و بکاپ دیتابیس را جداگانه تنظیم کن. نصب Certbot فقط ابزار را آماده می‌کند و گواهی صادر نمی‌کند.

## ۴. اگر GitHub یا APT جواب نداد

| نشانه | چه کاری انجام دهی؟ |
| --- | --- |
| خطای APT، کلید یا resolving | مخازن تنظیم‌شده، DNS و ساعت سرور را بررسی کن. اسکریپت برای رفع خطا اعتبارسنجی APT را خاموش نمی‌کند. |
| خطای دانلود یا timeout | یک Asset واقعی را با `bash scripts/doctor.sh --asset 'HTTPS_ASSET_URL'` آزمایش کن؛ باز شدن صفحهٔ GitHub کافی نیست. در صورت مشکل، از [راهنمای انتقال فایل](offline.md) استفاده کن. |
| خطای هش اسکریپت یا بسته | نصب متوقف می‌شود. دستور را دوباره از README مطابق نسخه بردار و فایل را مستقلاً تأیید کن. هیچ بررسی هش یا امضایی را دور نزن. |
| شکست FPM | لاگ سرویس متناسب با نسخهٔ خودت را بخوان. اگر بازگشت تأیید نشد، قبل از هر کار مسیر `current` و وضعیت سرویس را بررسی کن؛ نسخهٔ قبلی یا فایل‌های داده را پاک نکن. |

اگر دستور تک‌خطی به CDN نرسید، با کل پوشهٔ scripts بازبینی‌شده و یک بستهٔ منتقل‌شده این‌طور دوباره اجرا کن:

```bash
sudo bash scripts/bootstrap.sh php84 --from-dir /path/to/php-bundle
```

در حالت محلی هیچ اسکریپت یا Asset از گیت‌هاب دریافت نمی‌شود، اما نصب وابستگی‌های Ubuntu هنوز ممکن است به APT نیاز داشته باشد. دستورها و بررسی منشأ هر محصول در [راهنمای فایل محلی](offline.md) آمده‌اند.
