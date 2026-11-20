# docker-php82-fpm

Shared PHP 8.4 FPM image based on `serversideup/php`. The repository name is historical.

Current release is `princeamd/php84-fpm:8.4.28-r0` for Linux amd64.

PHP 8.4.28 fixes CVE-2026-115560. The image keeps the existing session upload
progress setting in `/usr/local/etc/php/conf.d/zz-session-security.ini`.
Ordinary file uploads remain enabled.

The build applies the [Canonical backport for CVE-2026-6653](https://ubuntu.com/security/notices/USN-8456-1)
to the Debian Trixie libxml2 source and installs the resulting Debian package.
Trivy may still flag the package until Debian's advisory data reflects a fix.

```sh
docker build --platform linux/amd64 -t princeamd/php84-fpm:8.4.28-r0 .
docker push princeamd/php84-fpm:8.4.28-r0
```

Pin application Dockerfiles and CI images to the release tag. Rebuild derived
application images and recreate running containers to apply the update.
