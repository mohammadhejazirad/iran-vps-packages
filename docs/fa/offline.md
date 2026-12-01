# انتقال و نصب آفلاین بسته‌ها

اگر دانلود از GitHub Releases روی VPS ایران مسدود است، **تمام** Assetهای Release مناسب سیستم و فایل `SHA256SUMS` را از یک ماشین قابل‌دسترسی دریافت کنید. **هش را از یک منبع قابل‌اعتماد مستقل تأیید کنید**؛ فایل SHA منتشرشده در همان Release به‌تنهایی اثبات اصالت نیست.

1. از [Releases](https://github.com/mohammadhejazirad/iran-vps-packages/releases) نسخه سازگار با `noble-amd64` را انتخاب کنید؛ فایل‌های Docker و PHP را با هم مخلوط نکنید.
2. در سیستم دانلودکننده، `sha256sum -c SHA256SUMS` را در پوشه فایل‌ها اجرا کنید.
3. بسته‌ها را از طریق SSH به سرور منتقل کنید: `scp -P YOUR_SSH_PORT *.deb SHA256SUMS USER@SERVER:/tmp/ivps/`.
4. در سرور وارد `/tmp/ivps/` شوید و مجدداً `sha256sum -c SHA256SUMS` را اجرا کنید.
5. حتماً اطلاعات `dpkg-deb -f package.deb Package Architecture Version` را بررسی کنید؛ سپس برنامه APT را شبیه‌سازی کنید: `sudo apt-get -s install ./*.deb`. اگر بسته موجودی حذف می‌شود، متوقف شوید.
6. با وجود دسترسی به مخازن **پیش‌فرض Ubuntu** برای وابستگی‌ها، پس از تأیید موارد بالا `sudo apt-get install ./*.deb` را اجرا کنید.

این روش تمام وابستگی‌های Ubuntu را آفلاین نمی‌کند. برای سرور واقعاً Air-gapped، Dependency closure کامل باید جداگانه آماده شود؛ این پروژه فعلاً چنین ادعایی ندارد.
