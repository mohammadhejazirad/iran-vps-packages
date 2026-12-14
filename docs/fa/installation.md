# راهنمای نصب و استفاده روی VPS ایران

**الزام بلندمدت و اجباری پروژه:** همه نصب‌کننده‌ها و آپدیت‌ها باید روی **Ubuntu Server 22.04 / 24.04 / 26.04 LTS** تست و تأیید شوند. **این هدف هنوز برای Mirrorهای اصلی محقق نشده است**؛ دستورات این صفحه فعلاً برای Ubuntu 24.04 amd64 مستند هستند. [ماتریس پشتیبانی و معیارهای پذیرش](support-policy.md).

> نسخه آزمایشی: ابتدا روی ماشین مجازی Ubuntu Server 24.04 اجرا کنید. از سرور Production بکاپ داشته باشید.

## پیش‌نیاز

مدیریت‌کننده عمومی این پروژه پس از نصب با دستور `ivps` در دسترس قرار می‌گیرد. [راهنمای کامل مدیر نصب/آپدیت](lifecycle.md). برای نصب CLI، ابتدا فایل `scripts/ivps.sh` شاخه اصلی را دانلود و با `bash -n` بررسی کنید، سپس `sudo bash /tmp/ivps.sh self-update` را اجرا کنید. پشتیبانی نصب Mirrorهای اصلی هنوز Ubuntu 24.04 amd64 است، نه هر سه نسخه Ubuntu.

- Ubuntu Server **24.04** با معماری **amd64** برای بسته‌های Mirror شده Docker و PHP.
- اتصال به `api.github.com`، `raw.githubusercontent.com` و **فایل واقعی GitHub Releases**. دسترسی به صفحه GitHub به‌تنهایی کافی نیست.
- `curl`، `jq`، `ca-certificates`، `dpkg-deb` و `sha256sum` (از Mirror معمول Ubuntu نصب کنید).
- دسترسی `sudo`، فضای دیسک کافی و مخازن Ubuntu سالم برای Dependencyها.

نصب پیش‌نیازها از Mirror فعلی Ubuntu:

```bash
sudo apt-get update && sudo apt-get install -y ca-certificates curl jq gnupg coreutils util-linux
```

## Docker Engine + Compose + Buildx

[دانلود و مشاهده اسکریپت Docker](../../scripts/install/docker.sh)

نسخه سریع (ابتدا روی سرور آزمایشی اجرا کنید):

```bash
curl -fsSLo /tmp/ivps-docker.sh https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/install/docker.sh && sudo bash /tmp/ivps-docker.sh
```

نسخه مناسب برای بررسی امنیت قبل از نصب:

```bash
curl -fsSLo /tmp/ivps-docker.sh https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/install/docker.sh
less /tmp/ivps-docker.sh
sudo bash /tmp/ivps-docker.sh
```

نصب‌کننده Release مربوط به `docker-noble-amd64-*` را پیدا می‌کند، مجموعه پنج فایل `.deb` را دانلود می‌کند، هش و metadata را بررسی می‌کند، با APT شبیه‌سازی نصب انجام می‌دهد و **در صورت نیاز به حذف بسته‌های موجود، اجرا را متوقف می‌کند**. اگر `docker.io` قبلاً نصب شده است، بسته‌های تداخلی را بررسی کنید؛ اسکریپت به‌طور خودکار سرویس‌های قبلی را حذف نمی‌کند.

تست بدون دریافت Image از Docker Hub:

```bash
sudo systemctl status docker --no-pager
docker --version
sudo docker compose version
sudo docker buildx version
```

**نکته:** گروه `docker` دسترسی نزدیک به root دارد؛ اضافه‌کردن کاربر به آن در این پروژه خودکار انجام نمی‌شود.

## PHP 8.3 / 8.4 / 8.5 از منابع رسمی PHP.net

سورس PHP فقط از [صفحه دانلود رسمی PHP](https://www.php.net/downloads.php) و API رسمی آن در GitHub Actions دانلود می‌شود. امضای GPG با کلیدهای ثبت‌شده در [فهرست رسمی کلیدهای PHP](https://www.php.net/gpg-keys.php) بررسی می‌شود. فایل اصلی بدون تغییر در GitHub Releases با برچسب `php-src-8.x.y` منتشر می‌شود. فایل‌های قدیمی Sury در ریپازیتوری باقی می‌مانند اما نصب‌کننده جدید هرگز از آن‌ها استفاده نمی‌کند.

**سرور پشتیبانی‌شده:** Ubuntu 24.04 amd64 با حداقل حدود ۲ گیگابایت RAM (برای کامپایل بهتر است RAM و Swap بیشتر باشد)، فضای دیسک چند گیگابایت، systemd و مخازن Ubuntu در دسترس برای کتابخانه‌های ساخت.

نصب PHP 8.3:

```bash
curl -fsSLo /tmp/ivps-php.sh https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/install/php.sh && sudo PHP_MINOR=8.3 bash /tmp/ivps-php.sh
```

نصب PHP 8.4:

```bash
curl -fsSLo /tmp/ivps-php.sh https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/install/php.sh && sudo PHP_MINOR=8.4 bash /tmp/ivps-php.sh
```

نصب PHP 8.5:

```bash
curl -fsSLo /tmp/ivps-php.sh https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/install/php.sh && sudo PHP_MINOR=8.5 bash /tmp/ivps-php.sh
```

بعد از نصب مسیرها و سرویس‌ها جدا هستند:

```bash
/opt/iran-vps/php/8.3/current/bin/php -v
/opt/iran-vps/php/8.4/current/bin/php -v
/opt/iran-vps/php/8.5/current/bin/php -v
sudo systemctl status ivps-php83 --no-pager
sudo systemctl status ivps-php84 --no-pager
sudo systemctl status ivps-php85 --no-pager
```

سوکت PHP-FPM: `/run/ivps-php83/fpm.sock`، `/run/ivps-php84/fpm.sock` و `/run/ivps-php85/fpm.sock`. در پیکربندی Nginx برای هر پروژه باید سوکت موردنظر را انتخاب کنید. افزونه‌های رایج Laravel (mbstring، PDO، MySQL، PostgreSQL، SQLite، GD، intl، zip، curl، XML و ... ) از سورس اصلی ساخته می‌شوند. **این دستور هیچ نسخه‌ای از PHP سیستم را حذف یا پیش‌فرض `/usr/bin/php` را تغییر نمی‌دهد.** برای PHP 8.5، OPcache در خود PHP وجود دارد و فایل جداگانه `opcache.so` بارگذاری نمی‌شود.

برای استفاده در Production ابتدا تمام موارد را در محیط آزمایشی نصب و بررسی کنید؛ موفقیت انتشار سورس به‌تنهایی موفقیت کامپایل یا نصب روی VPS واقعی را تضمین نمی‌کند.

## نصب از مخازن پیش‌فرض Ubuntu

این موارد مشکل Mirror اختصاصی ندارند و فقط به Mirror استاندارد Ubuntu نیاز دارند. اسکریپت هیچ پورت یا Rule فایروال باز نمی‌کند.

```bash
curl -fsSLo /tmp/ivps-system.sh https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/install/system.sh && sudo bash /tmp/ivps-system.sh nginx
```

به‌جای `nginx` یکی از `mysql`، `postgresql`، `redis`، `git` یا `certbot` را وارد کنید. پیش از دسترسی عمومی، پسورد، bind address، authentication و UFW را بررسی کنید.

## Composer — میرور فایل اجرایی اصلی، بدون وابستگی به سایت Composer روی VPS

در این پروژه فایل `composer.phar` از [سایت رسمی Composer](https://getcomposer.org/download/) دریافت می‌شود. در GitHub Actions، هش SHA-256 منتشرشده توسط سایت اصلی و **attestation مخزن رسمی [composer/composer](https://github.com/composer/composer)** بررسی شده، سپس فایل اصلی بدون تغییر در GitHub Releases قرار می‌گیرد. مطابق توصیه Composer، **اسکریپت Installer خود Composer کپی یا بازنشر نمی‌شود**. این Mirror مستقل و غیررسمی است.

**پیش‌نیازها:** Ubuntu Server 24.04، PHP CLI، `curl`، `jq` و امکان دسترسی به GitHub Releases/CDN. در صورت استفاده از نصب‌کننده PHP همین پروژه، اسکریپت به‌ترتیب نسخه‌های PHP 8.5، 8.4 و 8.3 را شناسایی می‌کند. مسیر اجرای PHP را می‌توان با `COMPOSER_PHP_BIN` مشخص کرد.

**نصب آخرین Composer Stable با یک دستور:**

```bash
curl -fsSLo /tmp/ivps-composer.sh https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/install/composer.sh && sudo COMPOSER_CHANNEL=stable bash /tmp/ivps-composer.sh
```

**نصب Composer 2.2 LTS:**

```bash
curl -fsSLo /tmp/ivps-composer.sh https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/install/composer.sh && sudo COMPOSER_CHANNEL=lts bash /tmp/ivps-composer.sh
```

**انتخاب نسخه دقیق و PHP سفارشی:**

```bash
sudo COMPOSER_CHANNEL=stable COMPOSER_VERSION=2.11.3 COMPOSER_PHP_BIN=/opt/iran-vps/php/8.4/current/bin/php bash /tmp/ivps-composer.sh
```

بعد از نصب:

```bash
composer --version
command -v composer
ls -l /opt/iran-vps/composer/current
```

هر نسخه بدون بازنویسی نسخه‌های قبلی در `/opt/iran-vps/composer/releases/` ذخیره شده و فرمان مدیریت‌شده `/usr/local/bin/composer` به نسخه فعال اشاره می‌کند. اگر این مسیر از قبل توسط ابزار دیگری ایجاد شده باشد، نصب‌کننده **آن را خودکار جایگزین نمی‌کند**. برای تغییر نسخه، اسکریپت را با `COMPOSER_CHANNEL` یا `COMPOSER_VERSION` دوباره اجرا کنید.

**محدودیت:** این Mirror فقط خود برنامه Composer را تأمین می‌کند؛ برای `composer install` و `composer update` همچنان به مخازن بسته‌های PHP مانند Packagist یا Mirror جداگانه مورد اعتماد نیاز است. بررسی هش موجود در GitHub Release جایگزین منشأ معتبر ناشر نیست؛ GitHub Actions قبل از انتشار آن را با هش منبع رسمی و attestation ناشر تأیید می‌کند. دستورات `sudo` را پیش از اجرا بازبینی کنید.

## Google Chrome for Testing

ریپازیتوری مستقل: [install-google-chrome-server](https://github.com/mohammadhejazirad/install-google-chrome-server). قبل از نصب از نسخه مستندات و تست‌های همان پروژه استفاده کنید. مرورگر نیازمند کتابخانه‌های سیستم‌عامل است.

## بررسی مشکلات اتصال

```bash
curl -fsSLo /tmp/ivps-doctor.sh https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/doctor.sh && bash /tmp/ivps-doctor.sh
```

آدرس دانلود Release ممکن است پس از `302` به CDN دیگری برود. اگر فایل دریافت نمی‌شود، روی سرور دیگر دانلود کرده و با ابزار `scp` منتقل کنید؛ مطابق [راهنمای آفلاین](offline.md).

## خطاهای رایج

- `No published release`: ابتدا Workflow انتشار در GitHub Actions باید موفق باشد.
- `SHA256 verification failed`: از فایل استفاده نکنید؛ با اتصال سالم دوباره دانلود کنید.
- `APT wants to remove existing packages`: ابتدا تعارض نسخه‌ها را بررسی کنید؛ حذف خودکار ممنوع است.
- `Temporary failure resolving`: DNS یا Mirror Ubuntu مشکل دارد و باید جداگانه اصلاح شود.
- `Connection reset by peer`: محدودیت مسیر GitHub/CDN یا منبع اصلی؛ TLS verification را هرگز غیرفعال نکنید.

## نکات امنیتی

- فرمان تک‌خطی اجرای کد دانلودشده با دسترسی root است؛ برای سرور اصلی ابتدا فایل را با `less` بررسی و از Commit مشخص و قابل اعتماد استفاده کنید.
- مقدار SHA-256 در **همان Release** دلیل مستقل برای اصالت نیست؛ بررسی امضای upstream هنگام ساخت، ریشه اعتماد است.
- جایگزینی مخازن Ubuntu، غیرفعال‌کردن GPG، بازکردن پورت و حذف خودکار بسته‌های قبلی انجام نمی‌شود.
