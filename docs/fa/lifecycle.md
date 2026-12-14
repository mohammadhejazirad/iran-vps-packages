# IVPS lifecycle CLI — نصب، به‌روزرسانی و مدیریت نسخه

**سیاست پشتیبانی اجباری:** Ubuntu Server **22.04، 24.04 و 26.04 LTS** برای تمام محصولات دارای نصب/آپدیت باید به‌صورت مستقل تست شوند. فعلاً محدودیت نصب‌کننده‌های اصلی **Ubuntu 24.04 amd64 Beta** است، نه پشتیبانی واقعی هر سه نسخه. [جزئیات تست و معیار پذیرش](support-policy.md).

> Beta. کدهای این ابزار با دسترسی root اجرا می‌شوند. ابتدا روی VPS آزمایشی تست کنید و اسکریپت اولیه را پیش از اجرا بخوانید. انتشار در GitHub به معنی تست عملی در شبکه ایران نیست.

## نصب مدیریت‌کننده

روی Ubuntu 24.04 amd64 (برای PHP/Docker/Composer) پیش‌نیازها را نصب کنید:

```bash
sudo apt-get update
sudo apt-get install -y ca-certificates curl jq gnupg coreutils util-linux
curl -fsSLo /tmp/ivps.sh https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-packages/main/scripts/ivps.sh
less /tmp/ivps.sh
sudo bash /tmp/ivps.sh self-update
```

ابزار نسخه Commit شاخه `main` را از GitHub API دریافت می‌کند، فایل‌های اسکریپت را **از همان SHA** دانلود و Syntax آن‌ها را بررسی می‌کند. نسخه جدید زیر `/opt/iran-vps/manager/releases/<SHA>/` ذخیره شده و اشاره‌گر `current` تغییر می‌کند. نسخه‌های قدیمی مدیر حذف نمی‌شوند. **این مکانیزم، تأیید امضای مستقل GitHub Commit نیست**؛ به امنیت حساب و اتصال HTTPS به GitHub وابسته است. برای Production بهتر است SHA بررسی‌شده را ثابت نگه دارید.

```bash
ivps version
ivps list
ivps status
ivps doctor
sudo ivps self-update
```

## PHP

```bash
sudo ivps install php 8.4
sudo ivps install php 8.4 --global
sudo ivps update php 8.4 --global
sudo ivps install php 8.5
sudo ivps php use 8.5
php -v
ivps php extensions 8.5
ivps status php
sudo ivps php unset
```

- نصب جدید به سورس امضاشده PHP.net در GitHub Releases متکی است و روی VPS کامپایل می‌کند. فقط Ubuntu 24.04 amd64.
- `update php 8.4` آخرین patch منتشرشده شاخه 8.4 را نصب/فعال می‌کند؛ **به شاخه 8.5 نمی‌رود**. انتقال major/minor با `install php 8.5` و سپس `php use 8.5` صریح انجام می‌شود.
- هر شاخه سوکت PHP-FPM مستقل دارد. `php use` **فقط CLI سراسری** را تغییر می‌دهد؛ Nginx، FPM و Laravel site configuration را جابه‌جا نمی‌کند.
- `--global` یک launcher مدیریت‌شده زیر `/usr/local/bin/php` می‌سازد. اگر مسیر توسط نرم‌افزار دیگری مدیریت شود، عملیات متوقف می‌شود. `/usr/bin/php` تغییر نمی‌کند.
- نصب patch تکراری وقتی همان نسخه فعال است و FPM سالم است، کامپایل مجدد نمی‌کند. نسخه‌های قبلی در releases باقی می‌مانند. آپدیت پروژه‌های تولیدی پس از آزمایش سازگاری و دیتابیس انجام شود.

## Docker / Composer

```bash
sudo ivps install docker
sudo ivps update docker --allow-service-restart
sudo ivps install composer stable
sudo ivps update composer stable
sudo ivps install composer lts
```

آپدیت Docker می‌تواند روی کانتینرها و شبکه اثر بگذارد؛ پرچم restart برای آپدیت الزامی است. فقط بسته‌های mirror شده Docker با بررسی checksum و metadata و APT simulation نصب می‌شوند. نسخه جدید هرگز عمداً نسخه نصب‌شده را پایین نمی‌آورد. یک نتیجه CI موفق تضمین عدم اختلال در هر سرور واقعی نیست.

## برنامه‌های مخازن Ubuntu

```bash
sudo ivps install nginx
sudo ivps update nginx
sudo ivps install mysql
sudo ivps update mysql --allow-service-restart
sudo ivps install mariadb
sudo ivps update mariadb --allow-service-restart
sudo ivps install postgresql
sudo ivps update postgresql --allow-service-restart
sudo ivps install redis
sudo ivps update redis --allow-service-restart
sudo ivps install nodejs
sudo ivps update nodejs
sudo ivps install golang
sudo ivps update golang
sudo ivps install rust
sudo ivps update rust
```

این برنامه‌ها **از APT تنظیم‌شده سرور** نصب می‌شوند، نه از Mirror اختصاصی IVPS. نسخه‌های Node.js، Go و Rust الزاماً جدیدترین نسخه upstream نیستند. هیچ مخزن جدیدی خودکار اضافه نمی‌شود. APT قبل از نصب با simulation بررسی می‌شود؛ حذف بسته‌ها و کاهش نسخه رد می‌شود. نصب MySQL و MariaDB ممکن است با هم تداخل داشته باشد؛ بدون تأیید دستی بسته‌های موجود حذف نمی‌شوند.

**MongoDB** و نصب extensionهای مجزای خارج از سورس PHP هنوز پیاده‌سازی نشده‌اند. برای MongoDB منبع غیرقابل‌تأیید اضافه نمی‌کنیم. `ivps php extensions VERSION` فقط لیست extensionهای نصب‌شده را نمایش می‌دهد.

## تست و حدود تضمین

`bash tests/test-manager.sh` و GitHub Actions، syntax و interface را بررسی می‌کنند. تست واقعی روی VPS داخل ایران، دانلود فایل‌های CDN، کِیس‌های قطع شبکه، زمان‌سنجی مصرف RAM و Backup/Restore دیتابیس باید جداگانه اجرا شود. برای Production پیش از هر آپدیت از داده‌ها و تنظیمات بکاپ بگیرید.

اسکریپت‌ها اجرای نامعتبر و نصب Mirror تأییدنشده را رد می‌کنند، ولی **هیچ ابزار مدیریت بسته‌ای نمی‌تواند بدون تست سازگاری کاربردی تضمین کند همه برنامه‌ها بعد از آپدیت همیشه بدون اختلال کار می‌کنند.**
