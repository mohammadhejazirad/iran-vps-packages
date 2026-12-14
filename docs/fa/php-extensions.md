# راهنمای مدیریت افزونه‌های PHP در IVPS

مدیریت افزونه‌های PHP نسخه‌های 8.3، 8.4 و 8.5 که از سورس رسمی PHP.net و به‌صورت مستقل توسط IVPS کامپایل شده‌اند. افزونه‌های PHP سیستم‌عامل را به این PHPها متصل نکنید؛ هر نسخه PHP، ABI و مسیر تنظیمات جداگانه دارد.

## منو و دستورات

اجرای `ivps` بدون آرگومان، منوی تعاملی را باز می‌کند. گزینه PHP extensions شامل فهرست، نصب، آپدیت، فعال‌سازی و غیرفعال‌سازی است.

```bash
sudo ivps self-update
ivps
ivps php ext catalog
ivps php ext list 8.4
sudo ivps php ext install redis 8.4
sudo ivps php ext install mongodb 8.4
sudo ivps php ext install imagick 8.4
sudo ivps php ext install redis 8.5
sudo ivps php ext update redis 8.4
sudo ivps php ext disable redis 8.4
sudo ivps php ext enable redis 8.4
```

**برای فعال‌شدن در PHP-FPM:** بدون پرچم، افزونه در CLI فعال می‌شود ولی FPM فعلی ری‌استارت نمی‌شود. برای ری‌استارت آگاهانه، `--restart-fpm` را اضافه کنید. این کار ممکن است درخواست‌های جاری را قطع کند.

```bash
sudo ivps php ext install mongodb 8.4 --restart-fpm
sudo systemctl status ivps-php84 --no-pager
/opt/iran-vps/php/8.4/current/bin/php -m
```

## فهرست افزونه‌ها

| افزونه | کاربرد | وضعیت |
| --- | --- | --- |
| redis | Laravel Horizon، صف، کش و Valkey | اولویت بالا |
| mongodb | درایور PHP برای MongoDB، مستقل از نصب سرور MongoDB | اولویت بالا |
| imagick | بهینه‌سازی و پردازش تصویر | اولویت بالا |
| apcu | کش APCu | اولویت بالا |
| igbinary، msgpack | سریال‌سازی | اولویت بالا |
| memcached | اتصال به Memcached | اختیاری |
| amqp | RabbitMQ | اختیاری |
| yaml، mailparse | YAML و پردازش MIME | اختیاری |
| ssh2، rdkafka، uuid، protobuf | SFTP، Kafka، UUID و Protobuf | اختیاری |
| xdebug، pcov | توسعه و پوشش تست | نیازمند `--allow-dev` |
| grpc | بیلد سنگین و سازگاری پیچیده | هنوز آزمایشی و مسدود |

وجود نام افزونه در فهرست به معنی وجود Release تأییدشده برای آن نیست. اگر انتشار معتبر نباشد، نصب‌کننده بدون ادعای موفقیت خطا می‌دهد. نسخه‌های RC/Beta صرفاً به دلیل بزرگ‌تر بودن شماره نسخه به‌عنوان پایدار نصب نمی‌شوند.

## افزونه‌های Core

ماژول‌هایی مانند PDO، pdo_mysql، pdo_pgsql، pdo_sqlite، mysqli، mbstring، intl، zip، gd، bcmath، xml، curl، openssl، opcache، sodium و sockets جزو PHP رسمی هستند و PECL مستقل ندارند. برای بیلدهای جدید PHP پشتیبانی SOAP، XSL، GMP، Bzip2، FTP، Calendar، Shmop و System V IPC نیز اضافه شده است.

**PHP که از قبل کامپایل و نصب شده است به شکل خودکار با این تغییرات دوباره کامپایل نمی‌شود.** افزونه داخلی غایب نیازمند PHP Release جدید و فعال‌سازی کنترل‌شده آن است.

## امنیت

1. Action رسمی پروژه، آخرین انتشار پایدار PECL را از HTTPS وب‌سایت ناشر دانلود و package.xml، نسخه، نام، ساختار TAR و SHA-256 را ثبت می‌کند. بسته پیش از انتشار روی Ubuntu 24.04 با PHP 8.3 کامپایل و بارگذاری آزمایش می‌شود.
2. **PECL اکنون در مسیر جایگزینی با PIE قرار دارد** و الزاماً برای بسته‌ها امضای GPG مستقل ارائه نمی‌کند. هش منتشرشده داخل Mirror پروژه، امضای مستقل ناشر نیست. نتیجه تست و Release باید مشخص باشد.
3. VPS فقط سورس موجود در GitHub Releases همین ریپازیتوری را با Hash و manifest بررسی می‌کند. فرایند کامپایل با حساب بدون دسترسی root انجام می‌شود، سپس فایل نهایی و INI مخصوص PHP مقصد فعال می‌شود.
4. هنگام ارتقای Patch یک شاخه PHP، INIهای متعلق به IVPS به PHP جدید انتقال یافته و بارگذاری آن‌ها پیش از تغییر symlink بررسی می‌شود؛ در صورت ناسازگاری، ارتقای PHP متوقف می‌شود. تعویض Major، نیازمند نصب مجدد افزونه است.
5. نصب‌کننده در این مرحله فقط روی Ubuntu Server 24.04 amd64 ارزیابی شده است. پشتیبانی 22.04 و 26.04 طبق سند پروژه الزامی است اما هنوز تأیید نشده است.

## اقدام مدیر مخزن

GitHub Actions → Mirror verified stable PECL extension sources → Run workflow → انتخاب All یا افزونه مشخص. اجرای هفتگی نیز تعریف شده و انتشار فقط پس از موفقیت تست و بررسی checksum مجاز است. برای هر PHP 8.3/8.4/8.5 آزمون مجزا لازم است تا پشتیبانی Production ادعا شود.

هیچ اسکریپتی نمی‌تواند بدون بازبینی و تست تضمین کند همه افزونه‌های منتشرشده در اکوسیستم PHP سالم یا سازگارند. فهرست IVPS محدود و بررسی‌شده است.
