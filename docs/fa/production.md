# راهنمای استقرار Production و به‌روزرسانی خودکار IVPS

تاریخ بازبینی: ۱۵ دسامبر ۲۰۲۶

## معماری و وضعیت پشتیبانی

IVPS دو مسیر جداگانه دارد:

۱. **Mirror داخلی GitHub Releases**: PHP سورس رسمی و امضاشده، Docker/Composer (فعلاً محدود به Ubuntu 24.04 amd64)، PostgreSQL 16/18/19 و MariaDB 11.8/12.3 (بسته‌های APT امضاشده مربوط به Ubuntu 22.04/24.04/26.04)، Node.js نسخه‌های LTS 22/24/26 و Go نسخه‌های 1.26/1.27 (تا هنگام اتمام تست Workflow و انتشار Releaseهای مربوطه).

۲. **مخزن امضاشده سازنده به‌صورت مستقیم**: MongoDB Community 9.0/8.0، MySQL 8.4 LTS، Redis official و Nginx Stable/Mainline. این مسیر فایل‌های باینری را داخل GitHub Releases بازنشر نمی‌کند. سرور برای نصب و آپدیت باید به مخزن رسمی سازنده و Ubuntu APT دسترسی داشته باشد. قطع ارتباط CDN یا ممنوعیت‌های شبکه ایران موجب شکست واضح نصب می‌شود، نه نصب نصفه یا لغو اعتبار GPG.

**نباید از سبز بودن یک تست، پشتیبانی Production همه محصولات و همه Ubuntuها را نتیجه گرفت.** نصب اولیه و به‌روزرسانی دیتابیس دارای داده نیازمند تست بکاپ/بازگردانی و پایش مستقل است. PHP/Docker/Composer mirror-backed فعلاً Ubuntu 24.04 amd64 را هدف می‌گیرند.

## به‌روزرسانی با حفظ نسخه اصلی

مثلاً PHP 8.4.5 باید فقط به 8.4.6 یا Patch جدیدتر 8.4 برود؛ نه به 8.5:

```bash
sudo ivps self-update
ivps versions
sudo ivps update php 8.4
sudo ivps update nodejs 26
sudo ivps update golang 1.27
```

فرمان بدون نسخه `ivps update php` یا `ivps update nodejs` فقط وقتی مجاز است که دقیقاً **یک شاخه** از آن ابزار نصب شده باشد. اگر چند شاخه نصب است، نسخه باید صریح باشد. در مسیر آپدیت، نصب‌نبودن شاخه خطا است؛ برای نصب جدید از `install` استفاده کنید.

```bash
sudo ivps install nodejs 26 --global
node --version
npm --version
sudo ivps install golang 1.27 --global
go version
```

این دو ابزار به‌صورت نسخه‌های موازی در `/opt/iran-vps/runtime/` نصب می‌شوند. آپدیت نسخه جدید Patch را ابتدا در پوشه جدا می‌سازد، با اجرای باینری آزمایش می‌کند و سپس symlink شاخه را اتمیک تعویض می‌کند. نسخه قبلی برای بازیابی نگه داشته می‌شود. `--global` فقط Wrapperهای مشخص را در `/usr/local/bin` می‌سازد؛ فایل‌های `/usr/bin` تغییر نمی‌کنند و Wrapper مدیریت‌نشده بازنویسی نمی‌شود.

**آپدیت Node/Go روی دیسک، پردازش‌های در حال اجرا را خودکار ری‌استارت نمی‌کند.** برای برنامه‌های Node و برنامه‌های Go ساخته‌شده، Build و استقرار مستقل لازم است. تغییر Major به‌صورت خودکار ممنوع است.

## دیتابیس‌ها و Nginx

```bash
# Mirrorهای فعلی GitHub (بسته مخصوص Ubuntu)
sudo ivps install postgresql 18
sudo ivps update postgresql 18 --allow-service-restart --backup-confirmed
sudo ivps install mariadb 12.3
sudo ivps update mariadb 12.3 --allow-service-restart --backup-confirmed

# مخازن رسمی آنلاین با Signed-By و بررسی وابستگی‌ها
sudo ivps install mongodb 9.0
sudo ivps update mongodb 9.0 --allow-service-restart --backup-confirmed
sudo ivps install mysql 8.4
sudo ivps update mysql 8.4 --allow-service-restart --backup-confirmed
sudo ivps install redis official
sudo ivps update redis official --allow-service-restart --backup-confirmed
sudo ivps install nginx stable
sudo ivps update nginx stable --allow-service-restart
```

دستورهای APT پیش‌فرض Ubuntu (`ivps install mysql`، `ivps install redis`، `ivps install nginx`) همچنان در دسترس‌اند، ولی لزوماً آخرین Major ناشر را نصب نمی‌کنند. Ubuntu 26.04 بسته MySQL 8.4 در مخزن خود دارد. هنگام جابه‌جایی از بسته Ubuntu به بسته Oracle، Redis رسمی یا Nginx رسمی، **ابزار به‌صورت محافظه‌کارانه از بازنویسی منابع مدیریت‌نشده یا مهاجرت خودکار جلوگیری می‌کند**.

`--backup-confirmed` خودکار از داده بکاپ نمی‌گیرد و صرفاً اظهار تأیید کاربر است. برای Production قبل از هر آپدیت دیتابیس، Snapshot، بکاپ آفلاین تأییدشده، آزمایش Restore و پنجره نگه‌داری لازم است. حتی آپدیت Patch دیتابیس ممکن است سرویس را ری‌استارت کند یا تغییر ناسازگار داشته باشد.

## GitHub Actions خودکار

کاربر سرور لازم نیست روزانه دستی دنبال Patch جدید بگردد. ناشرهای رسمی از GitHub Actions طبق Cron اجرا می‌شوند، نسخه شاخه را از ناشر می‌گیرند، در حالت Mirror با امضا یا Hash مطابقت می‌دهند، روی محیط آزمایشی تست می‌کنند و Release مستقل جدید منتشر می‌کنند. برای PHP، Node و Go **هیچ‌گاه Release یک شاخه با Major شاخه دیگر جایگزین نمی‌شود**. سورس‌های قدیمی برای بررسی و Rollback حذف نمی‌شوند.

ناشر Runtime: `.github/workflows/sync-runtimes.yml` با اجرای زمان‌بندی‌شده دو بار در روز و انتخاب دستی شاخه. PHP، Docker، Composer، دیتابیس‌های Mirror و PECL هم Workflow مجزای زمان‌بندی‌شده دارند. همه Workflowها فقط پس از اعتبارسنجی در مخزن اصلی روی `main` بسته جدید منتشر می‌کنند. اجرای دستی در Actions امکان‌پذیر است.

**توجه:** انتشار خودکار روی GitHub به معنای اجرای اتوماتیک آپدیت روی VPS کاربران نیست. آپدیت روی سرور با `ivps update ...` و پس از گرفتن بکاپ/ارزیابی سرویس انجام می‌شود؛ روی سرور Production بدون سیاست Rollback و Snapshot خودکار تغییر نمی‌دهیم.

## گیت Production

- نسخه Ubuntu و معماری دقیق، امضای ناشر، Checksum و انطباق شاخه باید بررسی شوند.
- نصب تمیز، نصب تکراری، آپدیت Patch، سلامت سرویس و رفتار هنگام خطا باید در هر Ubuntu اعلام‌شده آزموده شوند.
- برای دیتابیس‌ها: اتصال واقعی، احراز هویت، نوشتن/خواندن داده، دوام داده پس از آپدیت و آزمون Restore ضروری است.
- برای Node/Go: تست اجرای نسخه، اجرای برنامه نمونه، حفظ انتخاب Major و بازگشت از خطا.
- سرور ایران باید ارتباط واقعی خود با مخزن Ubuntu/GitHub/Vendor را نشان دهد؛ GitHub-hosted Runner این مورد را ثابت نمی‌کند.

هدف پروژه **استقرار Production با شواهد عملی** است، نه تغییر کلمه Beta در README. هر محصول تا تأیید این گیت‌ها باید محدودیت فعلی خود را صریح نشان دهد.
