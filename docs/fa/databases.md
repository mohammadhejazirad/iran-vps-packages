# راهنمای منو و نسخه‌های دیتابیس IVPS

این سند سیاست پشتیبانی **Ubuntu Server 22.04، 24.04 و 26.04** را دنبال می‌کند. «قرار داشتن در منو» به معنی «موجود بودن Release تأییدشده برای نصب» نیست.

## منو

اجرای `ivps` یا `ivps menu` در ترمینال تعاملی، منوی نصب، آپدیت، نسخه‌ها، بررسی وضعیت و Doctor را باز می‌کند. در CI و حالت بدون TTY منو باز نمی‌شود. منو پیش از تغییر دادن سیستم، دستور اجرا را نشان داده و تأیید کاربر می‌گیرد.

```bash
ivps
ivps versions
ivps versions postgresql
ivps status php
sudo ivps self-update
```

## شاخه‌های نسخه‌دار

| محصول | شاخه‌ها | وضعیت فعلی |
| --- | --- | --- |
| PostgreSQL | 14 (EOL)، 16، 18، 19 | Mirror با امضای PGDG و سورس متناظر؛ وابسته به موفقیت انتشار |
| MariaDB | 11.8 LTS، 12.3 LTS | Mirror امضاشده همراه سورس؛ وابسته به موفقیت انتشار |
| MySQL | 8.4 LTS | نسخه انتخابی از Mirror در دسترس نیست؛ APT Ubuntu بدون تضمین نسخه |
| MongoDB | 8.0، 9.0 | Mirror فعلاً فعال نیست؛ Ubuntu 26.04 با 8.0 باید جدا بررسی شود |
| Redis | 8.2 / کانال جدیدتر | Mirror فعلاً فعال نیست؛ APT Ubuntu |
| Nginx | distro، stable، mainline | distro از Ubuntu APT؛ stable/mainline در برنامه Mirror |
| PHP | 8.3، 8.4، 8.5 | Mirror نسخه‌دار فعلاً Ubuntu 24.04 amd64 |

**PostgreSQL 14 پس از ۱۲ نوامبر ۲۰۲۶ از پشتیبانی خارج است** و فقط برای سازگاری میراثی با اعلام صریح مجاز خواهد بود؛ گزینه مناسبی برای Production جدید نیست.

### نصب

```bash
sudo ivps install postgresql 18
sudo ivps install postgresql 16
sudo ivps install postgresql 19
sudo ivps install postgresql 14 --allow-eol
sudo ivps install mariadb 12.3
sudo ivps install mariadb 11.8
sudo ivps install nginx
sudo ivps install mysql
sudo ivps install redis
```

برای نسخه‌دار PostgreSQL و MariaDB باید Tag همان محصول و Ubuntu مقصد قبلاً در GitHub Releases منتشر شده باشد؛ در غیر این صورت نصب‌کننده بدون تغییر سیستم خطا می‌دهد. بسته‌ها باید به نام و معماری و نسخه دقیق Ubuntu منطبق باشند و امضای InRelease، فهرست Packages، SHA-256 و metadata بسته مستقل از Mirror تأیید می‌شوند. وابستگی‌های عمومی هنوز از Ubuntu APT نصب می‌شوند.

### آپدیت Patch با رضایت کاربر

```bash
sudo ivps update postgresql 18 --allow-service-restart --backup-confirmed
sudo ivps update mariadb 12.3 --allow-service-restart --backup-confirmed
```

**قبل از اجرای این دستورات، بکاپ واقعی بگیرید و بازیابی آن را آزمایش کنید.** پرچم backup-confirmed فقط اقرار کاربر است؛ ابزار بکاپ خودکار یا rollback کامل ندارد. Update تنها همان شاخه نصب‌شده را می‌پذیرد، اما می‌تواند سرویس دیتابیس را ری‌استارت کند. برای تغییر نسخه اصلی PostgreSQL باید pg_upgrade یا dump/restore با برنامه مستقل انجام شود.

## ناشر GitHub Actions

Workflow: `.github/workflows/sync-databases.yml`

ناشر فقط از شاخه اصلی و برای حساب نگه‌دارنده اجرا می‌شود. در حالت push روی main، ماتریس نسخه‌های پشتیبانی‌شده PostgreSQL 16/18/19 و MariaDB 11.8/12.3 روی هر سه Ubuntu آزمایش می‌شود؛ زمان‌بندی هفتگی نیز نسخه‌ها را تازه‌سازی می‌کند. PostgreSQL 14 فقط با تأیید دستی EOL منتشر می‌شود. در Actions، صاحب ریپازیتوری می‌تواند با Run workflow نسخه، Ubuntu و انتشار را انتخاب کند. هر Bundle باید از APT امضاشده ناشر و سورس متناظر تهیه و قبل از انتشار در Ubuntu تمیز نصب و SQL Query و Patch Update آن آزمایش شود. نسخه قدیمی 14 فقط با تأیید دستی EOL انتخاب می‌شود.

کاربر عمومی **بدون دسترسی Write** نمی‌تواند Workflow دستی را در ریپازیتوری اصلی اجرا کند؛ ولی می‌تواند ریپازیتوری را Fork کند و Workflows آن را در مخزن خودش اجرا کند. تنظیمات GitHub > Settings > Actions > General برای تأیید همه Pull Requestهای خارجی و Actor Allowlist باید جداگانه توسط مدیر تنظیم شوند.

## مواردی که هنوز تأیید نشده‌اند

کد برای MySQL/MongoDB/Redis، Nginx upstream و سایر نسخه‌ها در این مرحله صرفاً یک گزینه ثبت‌شده یا نصب APT دارد؛ هیچ Release رسمی با ادعای Mirror کامل برای آن‌ها نباید معرفی شود. حتی CI موفق دلیل بر اتصال خوب VPS ایران به GitHub/CDN نیست.

مستندات کیفیت و تست: [سیاست سازگاری](support-policy.md).
