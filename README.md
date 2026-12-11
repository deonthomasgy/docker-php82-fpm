# docker-php82-fpm

Shared PHP 8.4 FPM image based on `serversideup/php`. The repository name is historical.

The latest published release is `princeamd/php84-fpm:8.4.28-r0` for Linux amd64.
The source is at `8.4.28-r1`, which is built and tested but not pushed to Docker Hub
yet. Update this paragraph when it is.

PHP 8.4.28 fixes CVE-2026-115560. The image keeps the existing session upload
progress setting in `/usr/local/etc/php/conf.d/zz-session-security.ini`.
Ordinary file uploads remain enabled.

The build applies the [Canonical backport for CVE-2026-6653](https://ubuntu.com/security/notices/USN-8456-1)
to the Debian Trixie libxml2 source and installs the resulting Debian package.
Trivy may still flag the package until Debian's advisory data reflects a fix.

`8.4.28-r1` requires the MariaDB client packages at `1:11.8.9+ds-0+deb13u1` or
later (CVE-2026-49261, CVE-2026-48165, CVE-2026-48163, CVE-2026-44168 and
CVE-2026-107815) and replaces the cross-spawn 7.0.6 that npm 10 bundles with 7.1.2
(CVE-2026-137197 and CVE-2026-137199). No npm 10 release carries that fix, so
`scripts/patch-npm-cross-spawn.sh` swaps the package files in place and fails the
build if any copy below the fixed version is left.

`Dockerfile.runtime-security` applies the update on top of the published `r0`
image, so everything else stays as released. The main `Dockerfile` carries the same
requirements for a full rebuild.

```sh
# Security update of the published image (how 8.4.28-r1 was built and tested)
docker build --pull --platform linux/amd64 -f Dockerfile.runtime-security \
  -t princeamd/php84-fpm:8.4.28-r1 .

# Full rebuild
docker build --pull --platform linux/amd64 -t princeamd/php84-fpm:8.4.28-r1 .

docker push princeamd/php84-fpm:8.4.28-r1
```

Pin application Dockerfiles and CI images to the release tag. Rebuild derived
application images and recreate running containers to apply the update.
