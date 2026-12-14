# PHP 8.3 / 8.4 / 8.5 extension manager

IVPS installs curated stable PECL sources for its isolated official-source PHP installations. It builds with the selected interpreter's phpize/php-config, checks the ABI/module load, and writes version-specific managed INI entries.

```bash
sudo ivps self-update
ivps php ext catalog
ivps php ext list 8.4
sudo ivps php ext install redis 8.4
sudo ivps php ext install mongodb 8.4
sudo ivps php ext install imagick 8.4 --restart-fpm
sudo ivps php ext update redis 8.4
sudo ivps php ext disable redis 8.4
sudo ivps php ext enable redis 8.4
```

A successful CLI load is not proof the running PHP-FPM has reloaded. FPM restarts **only** with the explicit `--restart-fpm` option. Arrange a maintenance window and backups in production.

Curated PECL modules: redis, mongodb, imagick, apcu, igbinary, msgpack, xdebug, pcov, yaml, amqp, memcached, ssh2, rdkafka, uuid, mailparse, protobuf. The experimental grpc module is gated. Xdebug/PCOV require `--allow-dev` and are discouraged on production. Catalog presence is not Release availability; missing or failed mirrors are rejected.

Core/built-in extensions like PDO drivers, intl, zip, gd, mbstring, curl, etc. must be enabled in the official PHP source build; they are not PECL packages. Missing built-ins on previously compiled PHP need a new reviewed build.

**Supply-chain caveat:** PECL is being superseded by PIE. Most PECL archives do not have an independent upstream GPG signature. SHA-256 from the mirror's HTTPS source download and GitHub Action is an integrity record, **not an independent upstream signature**. The publisher validates source metadata and compiles/loads on PHP 8.3. The VPS installer recompiles for each target PHP minor and verifies the module before activation. Separate PHP 8.4/8.5 integration tests are required before full compatibility claims.

Initial supported target: **Ubuntu 24.04 amd64**. Ubuntu 22.04 and 26.04 are project requirements but not yet certified for this PHP-source extension path.
