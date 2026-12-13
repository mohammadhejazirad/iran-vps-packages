# میرور نسخه‌دار دیتابیس‌ها

هدف این بخش نصب **بستهٔ بومی amd64 همان نسخهٔ Ubuntu** از GitHub Release است، نه نصب مستقیم از سایت سازنده، نه Docker و نه نصب Ubuntu 24.04 روی 26.04. APT عادی Ubuntu برای وابستگی‌های سیستم‌عامل همچنان لازم است. این راهنما وضعیت انتشار را از وجود بستهٔ رسمی جدا می‌کند.

## جدول انتخاب و وضعیت انتشار

این جدول از فهرست‌های APT امضاشدهٔ ناشران در ۱۳ دسامبر ۲۰۲۶ استخراج شده است. اعداد نسخهٔ آن روزند؛ نصب‌کننده یک Tag و نسخهٔ دقیق سازگار را می‌سنجد.

| محصول | Ubuntu 22.04 (jammy) | Ubuntu 24.04 (noble) | Ubuntu 26.04 (resolute) | وضعیت |
| --- | --- | --- | --- | --- |
| [PostgreSQL](https://www.postgresql.org/download/linux/ubuntu/) | 18.7 / 19.0 | 18.7 / 19.0 | 18.7 / 19.0 | مسیر ساخت، کنترل منشأ، نصب و انتشار آزمایشی آماده؛ Release عمومی هنوز منتشر نشده |
| [MariaDB](https://mariadb.org/about/) | 11.8.10 / 12.3.4 | 11.8.10 / 12.3.4 | 11.8.10 / 12.3.4 | مسیر ساخت و انتشار آزمایشی آماده؛ Release عمومی هنوز منتشر نشده |
| [MySQL Community](https://repo.mysql.com/apt/ubuntu/dists/) | 8.4.13.1 / 9.7.4.1 | 8.4.13.1 / 9.7.4.1 | 8.4.13.1 / 9.7.4.1 | منشأ و سورس تأیید شده؛ انتشار عمومی بسته‌های Oracle با این مقصد تا تأیید شرایط بازتوزیع و صادرات متوقف است |
| [Redis](https://redis.io/docs/latest/operate/oss_and_stack/install/version-mgmt/) | 8.12.2 / 8.2.13 | 8.12.2 / 8.2.13 | 8.12.2 / 8.10.5 | بسته‌ها تأیید شدند؛ انتشار تا دستیابی به سورس دقیق همان بسته‌ها متوقف است |
| [MongoDB Community](https://www.mongodb.com/docs/community-platform-support/) | 8.0.40 / 9.0.9 | 8.0.40 / 9.0.9 | 9.0.9؛ در مخزن امضاشدهٔ 8.0 سرور DEB وجود ندارد | انتشار تا تأیید سورس متناظر و شرایط بازتوزیع متوقف است |

پیشنهاد برای سرورهای Laravel موجود: شاخهٔ اصلی پروژه را با صرف دیدن نسخهٔ جدید عوض نکن. در محیط تازه اگر نیاز پروژه اجازه می‌دهد PostgreSQL 18 و MySQL 8.4 LTS انتخاب محافظه‌کارانه‌تری هستند. MariaDB را فقط در صورت سازگاری برنامه انتخاب کن؛ جایگزین خودکار MySQL نیست. اگر الزام پروژه MongoDB 8.0 بدون Docker روی Ubuntu 26.04 است، تا زمان پیدا شدن DEB رسمی همان Ubuntu این مسیر را آماده حساب نکن.

## استفاده بعد از انتشار

**پیش از اجرای دستور، باید Tag مخصوص دیتابیس/شاخه/Ubuntu در [Releases](https://github.com/mohammadhejazirad/iran-vps-packages/releases) موجود باشد.** دستور عمداً روی میزبان دارای دیتابیس یا دادهٔ موجود متوقف می‌شود. از کپی کردن فایل‌های distro یا شاخهٔ دیگر خودداری کن. برای نصب عادی پکیج Ubuntu بدون نسخهٔ انتخابی، دستورهای قبلی README برقرارند.

<!-- BEGIN FA DATABASE QUICK COMMANDS -->
**PostgreSQL 18**

```bash
bash -c 'set -Eeuo pipefail; . /etc/os-release; [[ "$ID" == ubuntu ]] || { echo "Ubuntu required" >&2; exit 2; }; root(){ if [[ $(id -u) == 0 ]]; then "$@"; else sudo "$@"; fi; }; if ! command -v curl >/dev/null || [[ ! -s /etc/ssl/certs/ca-certificates.crt ]]; then root apt-get -o Acquire::Retries=3 update --error-on=any; root apt-get -o DPkg::Lock::Timeout=60 --no-remove install -y --no-install-recommends curl ca-certificates; fi; d=$(mktemp -d); cleanup(){ rm -rf -- "$d"; }; trap cleanup EXIT; curl --proto "=https" --proto-redir "=https" --tlsv1.2 -fsSL --retry 3 --connect-timeout 12 --max-time 60 https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/bootstrap.sh -o "$d/ivps.sh"; (cd "$d"; printf "%s  ivps.sh\n" d2c1203d133d9b09364580f399814151f96221867c59e8bcdfdb6087ecb6f8c2 | sha256sum --strict -c -); root bash "$d/ivps.sh" "$1"' -- postgresql18
```

**MariaDB 12.3**

```bash
bash -c 'set -Eeuo pipefail; . /etc/os-release; [[ "$ID" == ubuntu ]] || { echo "Ubuntu required" >&2; exit 2; }; root(){ if [[ $(id -u) == 0 ]]; then "$@"; else sudo "$@"; fi; }; if ! command -v curl >/dev/null || [[ ! -s /etc/ssl/certs/ca-certificates.crt ]]; then root apt-get -o Acquire::Retries=3 update --error-on=any; root apt-get -o DPkg::Lock::Timeout=60 --no-remove install -y --no-install-recommends curl ca-certificates; fi; d=$(mktemp -d); cleanup(){ rm -rf -- "$d"; }; trap cleanup EXIT; curl --proto "=https" --proto-redir "=https" --tlsv1.2 -fsSL --retry 3 --connect-timeout 12 --max-time 60 https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/bootstrap.sh -o "$d/ivps.sh"; (cd "$d"; printf "%s  ivps.sh\n" d2c1203d133d9b09364580f399814151f96221867c59e8bcdfdb6087ecb6f8c2 | sha256sum --strict -c -); root bash "$d/ivps.sh" "$1"' -- mariadb123
```
<!-- END FA DATABASE QUICK COMMANDS -->

در آخرین واژه می‌توانی postgresql18 را به postgresql19 یا mariadb123 را به mariadb118 عوض کنی. MariaDB 11.8 برای Galera به نسخهٔ مناسب بستهٔ galera-4 از مخزن امضاشدهٔ Ubuntu نیاز دارد؛ در این میرور Galera جداگانه بازتوزیع نمی‌شود. نسخهٔ پشتیبانی‌شده در Ubuntu Universe موجود است؛ اگر مخزن سرور فعال نیست، ابتدا به‌صورت جداگانه و با سیاست همان سرور تنظیمش کن.

### اگر CDN گیت‌هاب روی VPS کند یا مسدود بود

بستهٔ همان Tag را روی کامپیوتر متصل بگیر؛ Installer، InRelease، کلید، Packages.index، manifest و DEBهای همان Release را همراه نسخهٔ بازبینی‌شدهٔ scripts انتقال بده. سورس‌های متناظر از همان Release قابل دریافت‌اند و برای نصب روی VPS لازم نیست منتقل شوند. مثال:

```bash
sudo bash scripts/bootstrap.sh postgresql18 --from-dir /path/to/one-db-release
```

برای تأیید بدون نصب می‌توانی این حالت را اجرا کنی:

```bash
python3 scripts/install/database.py install postgresql 18 --verify-only --codename noble --from-dir /path/to/one-db-release
```

کلید اعتماد داخل نصب‌کننده ثابت است؛ فایل‌های Release به‌تنهایی مرجع اعتماد نیستند. امضای InRelease، نام suite و هش/اندازهٔ هر DEB بررسی می‌شود؛ بعد APT برنامهٔ نصب را شبیه‌سازی می‌کند. در صورت درخواست حذف یا ارتقای بستهٔ موجود، نصب متوقف می‌شود.

## نکته‌های حیاتی برای سرور اصلی

1. **اول بازیابی بکاپ را تمرین کن.** برای PostgreSQL از فایل منطقی یا نسخهٔ پایه با WAL، برای MySQL/MariaDB از روش سازگار همان نسخه، برای Redis از RDB/AOF به‌همراه ACL و تنظیمات، و برای MongoDB از روش سازگار با replica set و FCV استفاده کن. نگه داشتن فایل بکاپ بدون تست بازیابی کافی نیست.
2. **تغییر major را deploy عادی حساب نکن.** PostgreSQL به مسیر رسمی pg_upgrade یا dump/restore نیاز دارد. MySQL 8.4/9.7 و MariaDB را جای هم نصب نکن. آزمایش اتصال PDO با caching_sha2_password و سازگاری افزونه‌ها را انجام بده. Redis و MongoDB هم تغییر فرمت داده و آزمون rollback جداگانه دارند.
3. **ابتدا loopback یا شبکهٔ خصوصی.** ابزار قوانین فایروال یا auth، رمز مدیریتی یا bind را بازنویسی نمی‌کند. بعد از نصب با ss و یک کوئری واقعی local وضعیت را بررسی کن. روی MongoDB سازگاری CPU با AVX و نسخهٔ kernel را هم قبل از نصب بررسی کن.
4. **محدودیت بازتوزیع را دور نزن.** [مجوز PostgreSQL](https://www.postgresql.org/about/licence/) و مجوز ابزارهای بسته‌بندی مثل postgresql-common جدا هستند. برای MariaDB و کمک‌ابزارهای GPL، سورس مطابق نسخه هم‌زمان با باینری در همان Release لازم است. [مجوز Redis](https://redis.io/legal/licenses/) و [SSPL MongoDB](https://www.mongodb.com/legal/licensing/server-side-public-license) را با تعهد سورس متناظر بررسی کن. [سیاست تجاری Oracle](https://www.oracle.com/corporate/security-practices/corporate/governance/global-trade-compliance/) ایران را نام می‌برد؛ این بررسی دربارهٔ استثنا یا مجوز بستهٔ Community تصمیم حقوقی نمی‌گیرد و انتشار را پیش‌فرض فعال نمی‌کند.

## انتشار برای نگه‌دارنده

Workflow **Build and verify signed database mirrors** برای PostgreSQL و MariaDB ابتدا بسته و سورس دقیق را دریافت می‌کند. سپس در userspace تمیز همان Ubuntu نصب و یک کوئری محلی انجام می‌دهد. گزینهٔ publish پیش‌فرض خاموش است؛ فقط روی main و بعد از موفقیت تست، انتشار پیش‌نویس ساخته و فایل‌های بارگذاری‌شده با digest و اندازه کنترل می‌شوند. تست کانتینری تضمین خوانایی CDN از داخل ایران یا کارکرد روی VPS واقعی نیست.
