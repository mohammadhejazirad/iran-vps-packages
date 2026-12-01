# راهنمای نصب و استفاده روی VPS ایران

> نسخه آزمایشی: ابتدا روی ماشین مجازی Ubuntu Server 24.04 اجرا کنید. از سرور Production بکاپ داشته باشید.

## پیش‌نیاز

- Ubuntu Server **24.04** با معماری **amd64** برای بسته‌های Mirror شده Docker و PHP.
- اتصال به `api.github.com`، `raw.githubusercontent.com` و **فایل واقعی GitHub Releases**. دسترسی به صفحه GitHub به‌تنهایی کافی نیست.
- `curl`، `jq`، `ca-certificates`، `dpkg-deb` و `sha256sum` (از Mirror معمول Ubuntu نصب کنید).
- دسترسی `sudo`، فضای دیسک کافی و مخازن Ubuntu سالم برای Dependencyها.

نصب پیش‌نیازها از Mirror فعلی Ubuntu:

```bash
sudo apt-get update && sudo apt-get install -y ca-certificates curl jq coreutils util-linux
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

## PHP 8.4 / 8.5 برای Laravel

[اسکریپت نصب PHP](../../scripts/install/php.sh) — بسته‌ها از Releaseهای نسخه‌بندی‌شده منبع امضاشده Sury دریافت می‌شوند.

PHP 8.4:

```bash
curl -fsSLo /tmp/ivps-php.sh https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/install/php.sh && sudo PHP_MINOR=8.4 bash /tmp/ivps-php.sh
```

PHP 8.5:

```bash
curl -fsSLo /tmp/ivps-php.sh https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/install/php.sh && sudo PHP_MINOR=8.5 bash /tmp/ivps-php.sh
```

بعد از نصب:

```bash
php8.4 -v
php8.4 -m
sudo systemctl status php8.4-fpm --no-pager
```

افزونه‌های رایج `curl`، `mbstring`، `xml`، `zip`، `bcmath`، `intl`، `mysql`، `pgsql`، `sqlite3` و `gd` در پروفایل قرار دارند. **OPcache** در PHP 8.4 به‌صورت بسته جداگانه اضافه می‌شود؛ در PHP 8.5 این قابلیت بخشی از خود PHP است و بسته `php8.5-opcache` وجود ندارد. اگر در Release بسته‌ای موجود نباشد، نصب‌کننده خطا می‌دهد. وابستگی‌های Ubuntu از Mirror عادی سیستم دریافت می‌شوند. **اگر قبلاً PHP از PPA قدیمی Ondřej یا Sury دیگری نصب کرده‌اید، ابتدا تعارض منابع و نسخه‌های موجود را بررسی کنید.** این ابزار تنظیمات Nginx یا اپلیکیشن Laravel را عوض نمی‌کند.

## نصب از مخازن پیش‌فرض Ubuntu

این موارد مشکل Mirror اختصاصی ندارند و فقط به Mirror استاندارد Ubuntu نیاز دارند. اسکریپت هیچ پورت یا Rule فایروال باز نمی‌کند.

```bash
curl -fsSLo /tmp/ivps-system.sh https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/install/system.sh && sudo bash /tmp/ivps-system.sh nginx
```

به‌جای `nginx` یکی از `mysql`، `postgresql`، `redis`، `git` یا `certbot` را وارد کنید. پیش از دسترسی عمومی، پسورد، bind address، authentication و UFW را بررسی کنید.

## Composer

اگر به `getcomposer.org` دسترسی دارید و PHP نصب شده است:

```bash
curl -fsSLo /tmp/ivps-composer.sh https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/install/composer.sh && sudo bash /tmp/ivps-composer.sh
```

نصب‌کننده هش SHA-384 اسکریپت رسمی Composer را بررسی می‌کند. **این روش فعلاً Mirror GitHub برای Composer نیست** و برای اجرا به سایت اصلی Composer نیاز دارد.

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
