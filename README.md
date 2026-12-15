# Iran VPS Packages | بسته‌های نرم‌افزاری برای VPS ایران

[فارسی](#فارسی) · [English](#english) · [Security](SECURITY.md) · [Releases](https://github.com/mohammadhejazirad/iran-vps-packages/releases)

> **Production readiness is evidence-based.** IVPS provides verified mirrors for selected products and signed online APT options for others; it is **not** a full Ubuntu mirror. Features are not certified on a specific Ubuntu until install/update/service/failure-path tests pass. See [production deployment and patch policy](docs/fa/production.md).

## فارسی

### آپدیت امنیتی خودکار در همان شاخه و نصب دیتابیس‌ها

ناشرهای GitHub Actions اکنون برای کشف و انتشار Patchهای جدید زمان‌بندی دارند؛ برای مثال PHP **8.4.x** بدون تغییر به 8.5، Node.js **26.x** بدون تغییر به 27 و Go **1.27.x** بدون تغییر به 1.28 به‌روزرسانی می‌شود.

```bash
sudo ivps self-update
sudo ivps update php 8.4
sudo ivps install nodejs 26 --global
sudo ivps update nodejs 26
sudo ivps install golang 1.27 --global
sudo ivps update golang 1.27
sudo ivps install mongodb 9.0
sudo ivps install mysql 8.4
sudo ivps install redis official
sudo ivps install nginx stable
```

**دقت:** MongoDB، MySQL، Redis و Nginx در حالت `official`/`stable` از مخازن APT امضاشده **خود سازنده** دریافت می‌شوند؛ هنوز Mirror داخلی GitHub برای باینری آن‌ها نداریم. دسترسی مستقیم از VPS به دامنه رسمی لازم است. Node.js و Go پس از سبز شدن Workflow مربوطه، بسته‌های امضاشده/هش‌تأییدشده را در GitHub Releases منتشر می‌کنند. برای محیط Production، [سند عملیاتی نصب، آپدیت و بازیابی](docs/fa/production.md) را بخوانید.


### مدیریت افزونه‌های PHP (Redis / MongoDB / Imagick / ...)

IVPS از افزونه‌های PECL با سورس نسخه‌دار برای PHP **8.3، 8.4 و 8.5** پشتیبانی اولیه دارد. برای مثال:

```bash
sudo ivps self-update
ivps php ext catalog
ivps php ext list 8.4
sudo ivps php ext install redis 8.4
sudo ivps php ext install mongodb 8.4
sudo ivps php ext install imagick 8.4
sudo ivps php ext update redis 8.4
```

افزونه‌ها برای PHP رسمی IVPS کامپایل می‌شوند، نه PHP سیستم‌عامل. انتشار سورس در GitHub Releases و تست کامپایل شرط نصب است؛ **فهرست شدن افزونه به معنی آماده بودن Release نیست**. برای فعال‌کردن در FPM، ری‌استارت صریح لازم است. [راهنمای جامع افزونه‌های PHP](docs/fa/php-extensions.md).


### منوی تعاملی و انتخاب نسخه

پس از نصب مدیریت‌کننده، اجرای **`ivps` بدون آرگومان** در ترمینال، منوی نصب، آپدیت، انتخاب نسخه و بررسی وضعیت را باز می‌کند. در اسکریپت‌های خودکار از آرگومان‌های CLI استفاده کنید:

```bash
ivps
ivps versions
ivps versions postgresql
sudo ivps install postgresql 18
sudo ivps install mariadb 12.3
sudo ivps install nginx
```

**PostgreSQL 16/18/19 و MariaDB 11.8/12.3** دارای Releaseهای امضاشده مخصوص هر سه Ubuntu هستند؛ PostgreSQL 14 پایان پشتیبانی دارد. **MySQL، MongoDB، Redis و Nginx stable/mainline Mirror داخلی GitHub ندارند ولی مسیر آنلاین APT امضاشده رسمی دارند**. نصب بدون نسخه MySQL/Redis/Nginx نیز از Ubuntu APT انجام می‌شود. [راهنمای منو و دیتابیس‌ها](docs/fa/databases.md).


### نصب مدیریت‌کننده IVPS از شاخه اصلی (main)

برای دریافت اسکریپت نصب و آپدیت برنامه‌ها، ابتدا ابزار CLI عمومی را نصب کنید:

```bash
sudo apt-get update
sudo apt-get install -y --no-install-recommends ca-certificates curl jq gnupg coreutils util-linux
curl -fsSLo /tmp/ivps.sh https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/ivps.sh
bash -n /tmp/ivps.sh && sudo bash /tmp/ivps.sh self-update
ivps version
ivps list
ivps status php
```

برای نمونه: `sudo ivps install php 8.4 --global` یا `sudo ivps update php 8.4`. برای ارتقای CLI در آینده: `sudo ivps self-update`. **فایل دانلودشده را پیش از اجرای sudo بازبینی کنید.** در حال حاضر نصب‌کننده‌های Mirror اختصاصی PHP، Docker و Composer فقط روی **Ubuntu 24.04 amd64** پشتیبانی آزمایشی دارند؛ نصب و آپدیت از APT بر اساس نسخه مخازن تنظیم‌شده سرور برای سه نسخه Ubuntu در دسترس است. [راهنمای عملیات](docs/fa/lifecycle.md).


### الزام پشتیبانی از سه نسخه Ubuntu Server

**هدف الزامی پروژه:** همه ابزارهای نصب، آپدیت و مدیریت نسخه برای هر سه نسخه **Ubuntu Server 22.04 LTS، 24.04 LTS و 26.04 LTS** باید پیاده‌سازی و به‌صورت مستقل تست شوند. هیچ محصولی نباید قبل از موفقیت تست نصب تمیز، نصب مجدد، آپدیت، اجرای سرویس و سناریوهای خرابی روی هر سه نسخه «پشتیبانی کامل» یا «آماده Production» اعلام شود.

**وضعیت فعلی با هدف متفاوت است:** نصب‌کننده‌های Mirror اصلی PHP، Docker و Composer فعلاً محدود به **Ubuntu 24.04 amd64 (Beta)** هستند؛ پشتیبانی 22.04 و 26.04 هنوز پیاده‌سازی/تأیید نشده است. [معیارهای پذیرش و ماتریس الزامی سازگاری](docs/fa/support-policy.md).


هدف: نصب آسان و قابل ممیزی نرم‌افزارهای رایج روی VPSهای ایران، مخصوصاً بسته‌هایی که منابع اختصاصی آن‌ها محدود یا مسدود هستند. هر برنامه پوشه، منبع رسمی، Workflow انتشار، اسکریپت نصب و مستندات خودش را دارد؛ فایل‌های باینری بزرگ در **GitHub Releases** قرار می‌گیرند، نه در تاریخچه Git.

### راهنمای سریع نصب

برای **Ubuntu Server 24.04 amd64** ابتدا پیش‌نیازها را با Mirror عادی Ubuntu نصب کنید:

```bash
sudo apt-get update && sudo apt-get install -y ca-certificates curl jq coreutils util-linux
```

**Docker Engine + CLI + Compose + Buildx** از Release منتخب GitHub:

```bash
curl -fsSLo /tmp/ivps-docker.sh https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/install/docker.sh && sudo bash /tmp/ivps-docker.sh
```

**PHP 8.3 / 8.4 / 8.5 + PHP-FPM + افزونه‌های Laravel** از **سورس رسمی PHP.net** (کامپایل مستقل در سرور):

```bash
curl -fsSLo /tmp/ivps-php.sh https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/install/php.sh && sudo PHP_MINOR=8.4 bash /tmp/ivps-php.sh
```

برای PHP 8.3 یا 8.5 به‌ترتیب مقدار `PHP_MINOR=8.3` یا `PHP_MINOR=8.5` را تنظیم کنید. هر شاخه در مسیر مستقل `/opt/iran-vps/php/8.x/` همراه سرویس FPM مجزا نصب می‌شود؛ `/usr/bin/php` سیستم تغییر نمی‌کند. اسکریپت سورس رسمی امضاشده PHP را از GitHub Releases دریافت، امضا و SHA-256 را بررسی و روی سرور کامپایل می‌کند. **این روش بسته‌های Sury یا بسته‌های PHP از Mirror شخص ثالث را نصب نمی‌کند.** کامپایل و نصب وابستگی‌های Ubuntu زمان‌بر است؛ ابتدا روی VPS آزمایشی تست کنید.

**Composer (Stable / LTS)** از فایل اجرایی اصلی و امضاشده Composer.org، منتشرشده در GitHub Releases (بدون نیاز سرور به getcomposer.org):

```bash
curl -fsSLo /tmp/ivps-composer.sh https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/install/composer.sh && sudo COMPOSER_CHANNEL=stable bash /tmp/ivps-composer.sh
```

برای LTS مقدار `COMPOSER_CHANNEL=lts` و برای نسخه دقیق `COMPOSER_VERSION=2.11.3` را تنظیم کنید. نیازمند PHP CLI است؛ [آموزش کامل Composer](docs/fa/installation.md#composer--میرور-فایل-اجرایی-اصلی-بدون-وابستگی-به-سایت-composer-روی-vps).

**Nginx** از مخزن امضاشده Ubuntu (بدون Mirror اضافه):

```bash
curl -fsSLo /tmp/ivps-system.sh https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/install/system.sh && sudo bash /tmp/ivps-system.sh nginx
```

برای **MySQL**، **PostgreSQL**، **Redis**، **Git** یا **Certbot** آخر دستور `nginx` را با `mysql`، `postgresql`، `redis`، `git` یا `certbot` عوض کنید.

**تست تشخیصی بدون تغییر سرور:**

```bash
curl -fsSLo /tmp/ivps-doctor.sh https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/doctor.sh && bash /tmp/ivps-doctor.sh
```

**مهم:** دستورات تک‌خطی کد دانلودشده را با `sudo` اجرا می‌کنند. در سرور اصلی ابتدا [کد اسکریپت](scripts/install/docker.sh) را بازبینی کنید و ترجیحاً از نسخه ثابت Commit استفاده کنید. برای اولین آزمایش VirtualBox یا VPS آزمایشی مناسب است.

[آموزش کامل نصب فارسی](docs/fa/installation.md) · [نصب آفلاین فارسی](docs/fa/offline.md)

### وضعیت پشتیبانی

| نرم‌افزار | دسته | روش دریافت | وضعیت |
| --- | --- | --- | --- |
| Docker Engine, CLI, containerd, Buildx, Compose | `docker` | بسته‌های رسمی امضاشده → GitHub Releases | **Beta — نیازمند تست VPS** |
| PHP 8.3 / 8.4 / 8.5 و افزونه‌های Laravel | `php` | سورس رسمی `php.net` + امضای مدیر انتشار → GitHub Releases → کامپایل روی VPS | **Beta — نیازمند تست VPS** |
| Nginx | `nginx` | مخزن Ubuntu | اسکریپت آماده، بدون Mirror اختصاصی |
| MySQL | `mysql` | مخزن Ubuntu | اسکریپت آماده، بدون Mirror اختصاصی |
| PostgreSQL | `postgresql` | مخزن Ubuntu | اسکریپت آماده، بدون Mirror اختصاصی |
| Redis | `redis` | مخزن Ubuntu | اسکریپت آماده، بدون Mirror اختصاصی |
| Git و Certbot | `git`, `certbot` | مخزن Ubuntu | اسکریپت آماده |
| Composer Stable / LTS | `composer` | `getcomposer.org` PHAR + SHA-256 رسمی + attestation → GitHub Releases | **Beta — نیازمند تست VPS** |
| Chrome for Testing | `chrome` | [ریپازیتوری مستقل](https://github.com/mohammadhejazirad/install-google-chrome-server) | مستقل |
| Node.js / Go | `nodejs`, `golang` | سورس امضاشده Node / SHA رسمی go.dev → GitHub Releases | انتشار خودکار و تست سه Ubuntu در Workflow؛ نیازمند Release موفق |\n| MongoDB Community | `mongodb` | مخزن APT رسمی با Signed-By، آنلاین | نسخه 9.0/8.0؛ نیازمند دسترسی مستقیم و بررسی وضعیت سرور |\n| GitHub CLI, Caddy | `github-cli`, `caddy` | کاتالوگ | برنامه‌ریزی؛ هنوز نصب Mirror فعال نیست |

نرم‌افزارهای `planned` عمداً با دستور نصب نامعتبر نمایش داده نمی‌شوند. هر کدام پس از تأیید امضای منبع، وابستگی‌ها، مجوز بازتوزیع و تست نسخه Ubuntu به چرخه انتشار اضافه می‌شوند.

### انتشار و به‌روزرسانی هفتگی

- **GitHub Actions → Sync Docker Packages**: چهارشنبه‌ها، 04:17 UTC؛ با `Run workflow` اجرای دستی دارد.
- **GitHub Actions → Mirror verified Composer PHAR**: روزانه، Stable و LTS، همراه اجرای دستی و بررسی SHA-256 و attestation.
- **GitHub Actions → Mirror official PHP.net source**: روزی دو بار برای آخرین Patch شاخه‌های PHP 8.3/8.4/8.5؛ اجرای دستی نیز دارد.\n- **GitHub Actions → Mirror verified Node.js LTS and Go runtime patches**: روزی دو بار برای Node 22/24/26 و Go 1.26/1.27؛ انتشار پس از تست همه Ubuntuها.
- `force_verify=true` فایل‌های Release موجود را مجدداً دانلود و با Manifest بررسی می‌کند؛ فایل‌های منتشرشده بی‌دلیل جایگزین نمی‌شوند.
- Docker با فایل‌های `.deb` منتشر می‌شود. انتشارهای جدید PHP با برچسب `php-src-*` شامل فایل سورس اصلی `.tar.xz`، امضای GPG، کلید عمومی امضاکننده، `SHA256SUMS` و `manifest.json` هستند. انتشارهای قدیمی PHP مبتنی بر Sury فقط برای سابقه باقی می‌مانند و نصب‌کننده جدید آن‌ها را استفاده نمی‌کند.
- اگر مخزن Ubuntu معمولی سرور در دسترس نباشد، Dependencyهای سیستم‌عامل نیز ممکن است نصب نشوند.

### ساختار پروژه

```text
iran-vps-packages/
├── .github/workflows/       # Weekly, manual sync and CI
├── catalog/                 # Products, status, verified upstream URLs
├── scripts/sync/            # Download from verified vendor upstream
├── scripts/install/         # Copy/paste VPS installers
├── scripts/doctor.sh        # Read-only diagnostic
├── docs/fa/                 # مستندات فارسی
├── docs/en/                 # English documentation
├── tests/                   # Safety and structure checks
├── README.md
└── SECURITY.md
```

### امنیت و محدودیت‌ها

هیچ کلید خصوصی، توکن، فایل `.env` یا باینری حجیمی داخل Git نگهداری نمی‌شود. Workflowها حداقل دسترسی لازم (`contents: write` فقط برای Release publisher) دارند. منبع Docker با fingerprint مشخص و امضای APT کنترل می‌شود. فایل‌های PHP فقط از PHP.net دریافت می‌شوند و SHA-256 رسمی و امضای GPG مدیر انتشار با fingerprint مشخص بررسی می‌شوند. SHA-256 در Release **به‌تنهایی** اثبات اصالت ناشر نیست. تغییر `trusted=yes` یا غیرفعال‌کردن TLS/GPG ممنوع است.

فایل‌های Releases به Redirect و CDNهای GitHub وابسته‌اند. اگر روی VPS ایران بسته‌ها دریافت نشدند، باید از سیستم قابل‌دسترسی دیگری دانلود و با هش تطبیق داده شوند. این پروژه راه عبور از محدودیت شبکه را تضمین نمی‌کند. نرم‌افزارها مجوز مستقل خود را دارند و هرگونه بازتوزیع باید با مجوزهای آن‌ها سازگار باشد.

## English

### Security-patch automation without changing the selected runtime major

GitHub Actions discover new stable patches and publish versioned artifacts without crossing PHP 8.4.x, Node.js 26.x or Go 1.27.x into a different branch. Install and explicitly patch-update with `sudo ivps install nodejs 26 --global`, `sudo ivps update nodejs 26`, `sudo ivps install golang 1.27 --global`, `sudo ivps update golang 1.27` and `sudo ivps update php 8.4`.

MongoDB Community 9.0/8.0, MySQL 8.4, Redis official and Nginx stable/mainline are provisioned from **their official signed APT repositories online**; they are **not locally mirrored binary releases**. APT reachability and real backup/restore checks are mandatory for production. See the [production operating guide (Persian)](docs/fa/production.md).


### Version-specific PHP extension installation

The IVPS CLI supports curated stable PECL source builds for isolated PHP **8.3 / 8.4 / 8.5**. Use `ivps php ext catalog`, `sudo ivps php ext install redis 8.4`, `sudo ivps php ext install mongodb 8.5` and `sudo ivps php ext update imagick 8.4`. Source mirror publication and successful compatibility tests are prerequisites; an allowlisted extension is **not automatically a published artifact**. PHP-FPM restarts require explicit confirmation. [Extension guide](docs/en/php-extensions.md).


### Interactive IVPS menu and version selection

Launch **`ivps` without arguments** in a terminal to open the interactive install/update/version menu. Run `ivps versions` to see channels and actual mirror readiness. PostgreSQL 14/16/18/19 and MariaDB 11.8/12.3 have an **experimental signed-APT mirror publisher**; a product/OS-specific GitHub Release must exist before versioned installation can succeed. PostgreSQL 14 is EOL. MongoDB, Redis, MySQL and upstream Nginx are **not claimed mirrored** while provenance, redistribution and functional tests remain pending. The distro APT fallback remains available. [Persian database guide](docs/fa/databases.md).


### Install the public IVPS lifecycle manager from main

```bash
sudo apt-get update
sudo apt-get install -y --no-install-recommends ca-certificates curl jq gnupg coreutils util-linux
curl -fsSLo /tmp/ivps.sh https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/ivps.sh
bash -n /tmp/ivps.sh && sudo bash /tmp/ivps.sh self-update
ivps version
ivps list
ivps status php
```

Review the downloaded script before running it with sudo. Later run `sudo ivps self-update`. The current mirror-backed PHP/Docker/Composer installers remain **Ubuntu 24.04 amd64 beta**; distro-APT profiles use the Ubuntu repository versions available on the host. See [installation and version management](docs/fa/lifecycle.md) and [OS compatibility requirements](docs/en/support-policy.md).


### Required three-version Ubuntu Server compatibility

**Mandatory project requirement:** every install, upgrade and version-management workflow must work correctly on **Ubuntu Server 22.04 LTS, 24.04 LTS and 26.04 LTS**, each verified independently with fresh-install, repeatability, upgrade, service-health and failure-path tests. **This is a target, not a current compatibility claim.** PHP, Docker and Composer mirror installers currently target **Ubuntu 24.04 amd64 (beta)** only; 22.04 and 26.04 are not yet certified. See the [mandatory support/quality policy](docs/en/support-policy.md).


**Iran VPS Packages** is a small, auditable, selective repository for software that is difficult to download from upstream vendor channels on some Iranian Linux VPS networks. It is *not* an Ubuntu package mirror and does not replace APT's trust model.

### Quick start — Ubuntu 24.04 amd64

**Prerequisites** from your regular Ubuntu mirror:

```bash
sudo apt-get update && sudo apt-get install -y ca-certificates curl jq coreutils util-linux
```

**Docker + Compose + Buildx**, from a versioned, checksum-verified GitHub Release:

```bash
curl -fsSLo /tmp/ivps-docker.sh https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/install/docker.sh && sudo bash /tmp/ivps-docker.sh
```

**Official PHP.net 8.3 / 8.4 / 8.5 source builds with Laravel extensions**, isolated per PHP minor version:

```bash
curl -fsSLo /tmp/ivps-php.sh https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/install/php.sh && sudo PHP_MINOR=8.4 bash /tmp/ivps-php.sh
```

**Composer Stable / LTS**, verified official PHAR mirrored to GitHub Releases:

```bash
curl -fsSLo /tmp/ivps-composer.sh https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/install/composer.sh && sudo COMPOSER_CHANNEL=stable bash /tmp/ivps-composer.sh
```

Use `COMPOSER_CHANNEL=lts` for Composer 2.2 LTS. The publisher checks the official upstream SHA-256 and `composer/composer` attestation; the VPS checks the mirrored manifest and checksums. Requires an installed PHP CLI. [Detailed Composer guide](docs/en/installation.md).

**Nginx** from standard Ubuntu repositories (replace `nginx` with `mysql`, `postgresql`, `redis`, `git`, or `certbot` for other distro packages):

```bash
curl -fsSLo /tmp/ivps-system.sh https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/install/system.sh && sudo bash /tmp/ivps-system.sh nginx
```

**Read-only diagnostics**:

```bash
curl -fsSLo /tmp/ivps-doctor.sh https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/doctor.sh && bash /tmp/ivps-doctor.sh
```

Read the scripts before running downloaded code as root. Prefer pinning a reviewed Git commit for production systems. Workflows cannot guarantee that GitHub's asset CDN is reachable from your VPS.

[Complete English usage guide](docs/en/installation.md) · [Offline transfer guide](docs/en/offline.md)

### Scope, release policy and current status

Docker and official PHP.net 8.3/8.4/8.5 source builds are **beta mirror-backed installers** for **Ubuntu 24.04 amd64 only**. Docker uses official signed APT metadata. PHP uses official php.net source archives, official API SHA-256 digests, and pinned release-manager GPG keys. PHP versions are compiled on the VPS into separate prefixes and FPM services; they do not change system /usr/bin/php. This is not an independent signature for assets. **Do not assume production certification from successful GitHub Actions alone.**

MySQL, PostgreSQL, Redis and Nginx scripts use standard signed Ubuntu APT sources. Composer Stable/LTS is mirrored as the **unmodified official Composer.org PHAR** after upstream SHA-256 and GitHub attestation verification. Its upstream installer script is not redistributed. Chrome is covered in the [separate project](https://github.com/mohammadhejazirad/install-google-chrome-server). Node.js and Go have an official-source GitHub Releases publisher under integration verification; MongoDB has a guarded online vendor APT installer. Caddy and GitHub CLI remain catalogued but have no IVPS-specific mirror installer yet.

Maintainers can start weekly or on-demand publishing from **Actions → Sync Docker Packages** and **Sync PHP/Laravel packages**, or use `force_verify=true` to check a previously published immutable-version Release. Every Release provides `.deb` payloads, `manifest.json` and `SHA256SUMS`.

See [SECURITY.md](SECURITY.md) for disclosure, the trust boundary, and hardening. The MIT license governs this repository's own source code, **not mirrored third-party packages**.
