# Iran VPS Packages | بسته‌های نرم‌افزاری برای VPS ایران

[راهنمای فارسی](docs/fa/installation.md) · [انتقال با فایل محلی](docs/fa/offline.md) · [English](#english) · [Releases](https://github.com/mohammadhejazirad/iran-vps-packages/releases) · [Security](SECURITY.md)

## فارسی

این پروژه یک **میرور گزینشی آزمایشی** برای VPS ایران است. Docker، سورس رسمی PHP و فایل اجرایی Composer را از GitHub Releases می‌گیرد. بسته‌های سیستم و وابستگی‌ها همچنان از مخازن APT تنظیم‌شدهٔ Ubuntu می‌آیند. پروژه جایگزین کامل مخازن Ubuntu، Packagist، Docker Hub یا Let’s Encrypt نیست.

### نصب مستقیم با یک دستور

با SSH وارد VPS شو و **فقط دستور برنامهٔ موردنیازت** را کپی و اجرا کن. لازم نیست قبلش مخزن را clone کنی، متغیری تنظیم کنی یا خودت پیش‌نیازها را نصب کنی. برای حساب معمولی، sudo لازم است و ممکن است رمز بخواهد. اگر تازه می‌خواهی امتحان کنی، از Ubuntu 24.04 amd64 آزمایشی شروع کن.

دستور پیش از اجرای اسکریپت هش آن را بررسی می‌کند. ابزار نصب نسخهٔ Ubuntu و معماری را کنترل می‌کند، پیش‌نیازهای جاافتاده را از APT می‌گیرد، نصب‌کنندهٔ مقصد را تأیید می‌کند و مرحلهٔ خطا را نشان می‌دهد. اسکریپت‌های نصب فایل‌های Release را هم جداگانه بررسی می‌کنند.

<!-- BEGIN FA QUICK COMMANDS -->
**Docker Engine + Compose + Buildx**

```bash
bash -c 'set -Eeuo pipefail; . /etc/os-release; [[ "$ID" == ubuntu ]] || { echo "Ubuntu required" >&2; exit 2; }; root(){ if [[ $(id -u) == 0 ]]; then "$@"; else sudo "$@"; fi; }; if ! command -v curl >/dev/null || [[ ! -s /etc/ssl/certs/ca-certificates.crt ]]; then root apt-get -o Acquire::Retries=3 update --error-on=any; root apt-get -o DPkg::Lock::Timeout=60 --no-remove install -y --no-install-recommends curl ca-certificates; fi; d=$(mktemp -d); cleanup(){ rm -rf -- "$d"; }; trap cleanup EXIT; curl --proto "=https" --proto-redir "=https" --tlsv1.2 -fsSL --retry 3 --connect-timeout 12 --max-time 60 https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/bootstrap.sh -o "$d/ivps.sh"; (cd "$d"; printf "%s  ivps.sh\n" d2c1203d133d9b09364580f399814151f96221867c59e8bcdfdb6087ecb6f8c2 | sha256sum --strict -c -); root bash "$d/ivps.sh" "$1"' -- docker
```

**PHP 8.3 + PHP-FPM**

```bash
bash -c 'set -Eeuo pipefail; . /etc/os-release; [[ "$ID" == ubuntu ]] || { echo "Ubuntu required" >&2; exit 2; }; root(){ if [[ $(id -u) == 0 ]]; then "$@"; else sudo "$@"; fi; }; if ! command -v curl >/dev/null || [[ ! -s /etc/ssl/certs/ca-certificates.crt ]]; then root apt-get -o Acquire::Retries=3 update --error-on=any; root apt-get -o DPkg::Lock::Timeout=60 --no-remove install -y --no-install-recommends curl ca-certificates; fi; d=$(mktemp -d); cleanup(){ rm -rf -- "$d"; }; trap cleanup EXIT; curl --proto "=https" --proto-redir "=https" --tlsv1.2 -fsSL --retry 3 --connect-timeout 12 --max-time 60 https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/bootstrap.sh -o "$d/ivps.sh"; (cd "$d"; printf "%s  ivps.sh\n" d2c1203d133d9b09364580f399814151f96221867c59e8bcdfdb6087ecb6f8c2 | sha256sum --strict -c -); root bash "$d/ivps.sh" "$1"' -- php83
```

**PHP 8.4 + PHP-FPM**

```bash
bash -c 'set -Eeuo pipefail; . /etc/os-release; [[ "$ID" == ubuntu ]] || { echo "Ubuntu required" >&2; exit 2; }; root(){ if [[ $(id -u) == 0 ]]; then "$@"; else sudo "$@"; fi; }; if ! command -v curl >/dev/null || [[ ! -s /etc/ssl/certs/ca-certificates.crt ]]; then root apt-get -o Acquire::Retries=3 update --error-on=any; root apt-get -o DPkg::Lock::Timeout=60 --no-remove install -y --no-install-recommends curl ca-certificates; fi; d=$(mktemp -d); cleanup(){ rm -rf -- "$d"; }; trap cleanup EXIT; curl --proto "=https" --proto-redir "=https" --tlsv1.2 -fsSL --retry 3 --connect-timeout 12 --max-time 60 https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/bootstrap.sh -o "$d/ivps.sh"; (cd "$d"; printf "%s  ivps.sh\n" d2c1203d133d9b09364580f399814151f96221867c59e8bcdfdb6087ecb6f8c2 | sha256sum --strict -c -); root bash "$d/ivps.sh" "$1"' -- php84
```

**PHP 8.5 + PHP-FPM**

```bash
bash -c 'set -Eeuo pipefail; . /etc/os-release; [[ "$ID" == ubuntu ]] || { echo "Ubuntu required" >&2; exit 2; }; root(){ if [[ $(id -u) == 0 ]]; then "$@"; else sudo "$@"; fi; }; if ! command -v curl >/dev/null || [[ ! -s /etc/ssl/certs/ca-certificates.crt ]]; then root apt-get -o Acquire::Retries=3 update --error-on=any; root apt-get -o DPkg::Lock::Timeout=60 --no-remove install -y --no-install-recommends curl ca-certificates; fi; d=$(mktemp -d); cleanup(){ rm -rf -- "$d"; }; trap cleanup EXIT; curl --proto "=https" --proto-redir "=https" --tlsv1.2 -fsSL --retry 3 --connect-timeout 12 --max-time 60 https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/bootstrap.sh -o "$d/ivps.sh"; (cd "$d"; printf "%s  ivps.sh\n" d2c1203d133d9b09364580f399814151f96221867c59e8bcdfdb6087ecb6f8c2 | sha256sum --strict -c -); root bash "$d/ivps.sh" "$1"' -- php85
```

**Composer Stable**

```bash
bash -c 'set -Eeuo pipefail; . /etc/os-release; [[ "$ID" == ubuntu ]] || { echo "Ubuntu required" >&2; exit 2; }; root(){ if [[ $(id -u) == 0 ]]; then "$@"; else sudo "$@"; fi; }; if ! command -v curl >/dev/null || [[ ! -s /etc/ssl/certs/ca-certificates.crt ]]; then root apt-get -o Acquire::Retries=3 update --error-on=any; root apt-get -o DPkg::Lock::Timeout=60 --no-remove install -y --no-install-recommends curl ca-certificates; fi; d=$(mktemp -d); cleanup(){ rm -rf -- "$d"; }; trap cleanup EXIT; curl --proto "=https" --proto-redir "=https" --tlsv1.2 -fsSL --retry 3 --connect-timeout 12 --max-time 60 https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/bootstrap.sh -o "$d/ivps.sh"; (cd "$d"; printf "%s  ivps.sh\n" d2c1203d133d9b09364580f399814151f96221867c59e8bcdfdb6087ecb6f8c2 | sha256sum --strict -c -); root bash "$d/ivps.sh" "$1"' -- composer
```

**Composer 2.2 LTS**

```bash
bash -c 'set -Eeuo pipefail; . /etc/os-release; [[ "$ID" == ubuntu ]] || { echo "Ubuntu required" >&2; exit 2; }; root(){ if [[ $(id -u) == 0 ]]; then "$@"; else sudo "$@"; fi; }; if ! command -v curl >/dev/null || [[ ! -s /etc/ssl/certs/ca-certificates.crt ]]; then root apt-get -o Acquire::Retries=3 update --error-on=any; root apt-get -o DPkg::Lock::Timeout=60 --no-remove install -y --no-install-recommends curl ca-certificates; fi; d=$(mktemp -d); cleanup(){ rm -rf -- "$d"; }; trap cleanup EXIT; curl --proto "=https" --proto-redir "=https" --tlsv1.2 -fsSL --retry 3 --connect-timeout 12 --max-time 60 https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/bootstrap.sh -o "$d/ivps.sh"; (cd "$d"; printf "%s  ivps.sh\n" d2c1203d133d9b09364580f399814151f96221867c59e8bcdfdb6087ecb6f8c2 | sha256sum --strict -c -); root bash "$d/ivps.sh" "$1"' -- composer-lts
```

**Nginx**

```bash
bash -c 'set -Eeuo pipefail; . /etc/os-release; [[ "$ID" == ubuntu ]] || { echo "Ubuntu required" >&2; exit 2; }; root(){ if [[ $(id -u) == 0 ]]; then "$@"; else sudo "$@"; fi; }; if ! command -v curl >/dev/null || [[ ! -s /etc/ssl/certs/ca-certificates.crt ]]; then root apt-get -o Acquire::Retries=3 update --error-on=any; root apt-get -o DPkg::Lock::Timeout=60 --no-remove install -y --no-install-recommends curl ca-certificates; fi; d=$(mktemp -d); cleanup(){ rm -rf -- "$d"; }; trap cleanup EXIT; curl --proto "=https" --proto-redir "=https" --tlsv1.2 -fsSL --retry 3 --connect-timeout 12 --max-time 60 https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/bootstrap.sh -o "$d/ivps.sh"; (cd "$d"; printf "%s  ivps.sh\n" d2c1203d133d9b09364580f399814151f96221867c59e8bcdfdb6087ecb6f8c2 | sha256sum --strict -c -); root bash "$d/ivps.sh" "$1"' -- nginx
```
<!-- END FA QUICK COMMANDS -->

**MySQL، PostgreSQL، Redis، Git و Certbot:** همان دستور Nginx را کپی کن و فقط آخرین واژه، یعنی `nginx`، را به‌ترتیب با `mysql`، `postgresql`، `redis`، `git` یا `certbot` عوض کن. این‌ها از APT نصب می‌شوند؛ اسکریپت نسخهٔ MySQL را ثابت نمی‌کند، پورت فایروال باز نمی‌کند و برای Certbot گواهی نمی‌گیرد. بستهٔ توزیع ممکن است سرویس خودش را راه‌اندازی کند؛ پس پیش از عمومی کردن سرور، bind، احراز هویت و فایروال را بررسی کن.

### کدام نصب‌کننده را انتخاب کنم؟

| بسته | سیستم هدف | آنچه نصب می‌شود |
| --- | --- | --- |
| Docker | Ubuntu 24.04 amd64 | Engine، CLI، containerd، Compose و Buildx از Release؛ ایمیج‌ها جدا هستند |
| PHP 8.3 / 8.4 / 8.5 | Ubuntu 24.04 amd64 | PHP و FPM از سورس رسمی امضاشده؛ کامپایل روی VPS، بدون تغییر `/usr/bin/php` |
| Composer Stable / LTS | Ubuntu 24.04 | PHAR اصلی؛ در نبود PHP CLI، نسخهٔ CLI توزیع را نصب می‌کند؛ برای PHPهای جدید معمولاً Stable مناسب است |
| Nginx، MySQL، PostgreSQL، Redis، Git و Certbot | Ubuntu 22.04 / 24.04 / 26.04 | نسخهٔ موجود در APT عادی سرور، بدون میرور اختصاصی |
| Chrome for Testing | پروژهٔ مستقل | [راهنمای مخزن Chrome](https://github.com/mohammadhejazirad/install-google-chrome-server) |
| Node.js، MongoDB، Caddy و GitHub CLI | برنامه‌ریزی‌شده | هنوز دستور نصب میرور ندارند |

### میرور نسخه‌دار دیتابیس‌ها

[جدول Ubuntu و راهنمای فارسی دیتابیس‌ها](docs/fa/databases.md) نشان می‌دهد برای هر نسخهٔ Ubuntu چه بسته‌ای از منبع امضاشده پیدا شده و چه انتشارهایی هنوز در انتظار بررسی‌اند. نصب پیش‌فرض MySQL، Redis و PostgreSQL از APT بالا تغییری نکرده. بسته‌های نسخه‌دار فقط از GitHub Release سازگار نصب می‌شوند و اگر Release موجود نباشد به مخزن دیگری fallback نمی‌کنند.

### بعد از نصب چه کار کنم؟

- **Docker:** `sudo docker version`، `sudo docker compose version` و `sudo docker buildx version` را اجرا کن. اگر APT می‌خواهد بسته‌ای مثل Docker نصب‌شدهٔ قبلی را حذف کند، ابزار متوقف می‌شود؛ پیش از تغییر سرویس، از داده‌ها بکاپ بگیر و علت تعارض را بررسی کن.
- **PHP 8.4:** با `/opt/iran-vps/php/8.4/current/bin/php -v` و `systemctl status ivps-php84 --no-pager` بررسی کن. سوکت Nginx: `/run/ivps-php84/fpm.sock`. برای ۸٫۳ و ۸٫۵ به‌ترتیب عدد را به 83 و 85 تغییر بده. اگر همان نسخهٔ سالم فعال باشد، تکرار دستور آن را از نو کامپایل یا FPM را restart نمی‌کند. ارتقای واقعی FPM ممکن است وقفهٔ کوتاه داشته باشد؛ ابتدا روی آزمایشی انجامش بده.
- **Composer:** `composer --version` را بررسی کن. برای اینکه CLI دقیقاً با PHP یکی از سایت‌ها یکسان باشد، می‌توانی بدون تغییر PHP سیستم اجرا کنی: `/opt/iran-vps/php/8.4/current/bin/php /opt/iran-vps/composer/current/composer.phar --version`. برای پروژه، Composer را با کاربر عادی اجرا کن. فایل PHAR با وابستگی‌های پروژه فرق دارد و نصب آن Packagist را میرور نمی‌کند.

### اگر نصب متوقف شد

- **خطای APT / DNS / کلید:** سلامت DNS، ساعت و مخازن Ubuntu را بررسی کن. ابزار مخزن خراب را حذف نمی‌کند و بررسی امضا را خاموش نمی‌کند.
- **خطای GitHub یا timeout دانلود:** دسترسی صفحهٔ GitHub کافی نیست؛ باید فایل واقعی Release از CDN دریافت شود. اگر مسیر مشکل دارد، بسته را روی ماشین دیگری بگیر و طبق [راهنمای فایل محلی](docs/fa/offline.md) منتقل کن. حتی در حالت محلی، پکیج‌های پایهٔ Ubuntu ممکن است به APT نیاز داشته باشند.
- **خطای checksum:** فایل اجرا یا نصب نمی‌شود. دستور را دوباره از همین README بردار؛ اگر خطا پابرجاست، فایل را نصب نکن. روی VPS اصلی بهتر است از Commit بازبینی‌شده و هش معتبرِ مستقل هم استفاده کنی.
- **خطای شروع PHP-FPM:** خروجی `journalctl -u ivps-php84 -n 60 --no-pager` را ببین. ابزار در خطاهای مرحلهٔ فعال‌سازی مسیر قبلی را برمی‌گرداند و اگر برگشت تأیید نشود آن را صریح گزارش می‌کند. مسیرهای داده یا فایل‌های تنظیمات پروژه را پاک نکن.

[آموزش کامل فارسی: پیش‌نیاز، نسخهٔ دقیق، نصب و عیب‌یابی](docs/fa/installation.md)

### انتشار و منشأ بسته‌ها

GitHub Actions هفته‌ای یک بار Docker، PHP و Composer را با منبع رسمی مقایسه و منتشر می‌کند؛ اجرای دستی هم دارد. انتشارهای `php-src-*` سورس PHP.net هستند؛ نسخه‌های قدیمی Sury فقط برای سابقه مانده‌اند و این نصب‌کننده آن‌ها را انتخاب نمی‌کند. هش کنار فایل برای تشخیص خرابی مفید است اما خودش امضای مستقل ناشر نیست. کد این پروژه MIT است؛ مجوز فایل‌های بازتوزیع‌شده جداست. سبز بودن CI جای آزمایش نصب و بازیابی روی VPS ایران را نمی‌گیرد.

## English

Selective, beta mirror for restricted Ubuntu VPSs, not a full APT mirror. PHP/Docker target Ubuntu 24.04 amd64, Composer targets Ubuntu 24.04, and system packages come from configured Ubuntu APT sources on 22.04/24.04/26.04. Each command validates the bootstrap and chosen installer before execution and installs only missing prerequisites. Example:

<!-- BEGIN EN QUICK COMMANDS -->
```bash
bash -c 'set -Eeuo pipefail; . /etc/os-release; [[ "$ID" == ubuntu ]] || { echo "Ubuntu required" >&2; exit 2; }; root(){ if [[ $(id -u) == 0 ]]; then "$@"; else sudo "$@"; fi; }; if ! command -v curl >/dev/null || [[ ! -s /etc/ssl/certs/ca-certificates.crt ]]; then root apt-get -o Acquire::Retries=3 update --error-on=any; root apt-get -o DPkg::Lock::Timeout=60 --no-remove install -y --no-install-recommends curl ca-certificates; fi; d=$(mktemp -d); cleanup(){ rm -rf -- "$d"; }; trap cleanup EXIT; curl --proto "=https" --proto-redir "=https" --tlsv1.2 -fsSL --retry 3 --connect-timeout 12 --max-time 60 https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/bootstrap.sh -o "$d/ivps.sh"; (cd "$d"; printf "%s  ivps.sh\n" d2c1203d133d9b09364580f399814151f96221867c59e8bcdfdb6087ecb6f8c2 | sha256sum --strict -c -); root bash "$d/ivps.sh" "$1"' -- docker
```
<!-- END EN QUICK COMMANDS -->

Change only the last token to php83, php84, php85, composer, composer-lts, nginx, mysql, postgresql, redis, git or certbot. See the [installation guide](docs/en/installation.md), [local-bundle guide](docs/en/offline.md), and [trust model](SECURITY.md).
