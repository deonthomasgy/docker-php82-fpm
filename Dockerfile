# syntax=docker/dockerfile:1
FROM debian:trixie-slim@sha256:a72b4433de1cf7d6bae0c4cee74d0547f58601a643b3375f070c51600d63b6b2 AS libxml2-backport

# Debian Trixie has no package fix for CVE-2026-6653. Rebuild the Debian
# package with the Canonical USN-8456-1 patch for the same 2.9.14 source.
ADD --checksum=sha256:f0f8de7efd6370a8fe39a5c88e9a2ee9350ee2882ccc8aaf8ae8f30fbde34ff4 \
    https://launchpad.net/ubuntu/+archive/primary/+sourcefiles/libxml2/2.9.14+dfsg-1.3ubuntu3.8/libxml2_2.9.14+dfsg-1.3ubuntu3.8.debian.tar.xz \
    /tmp/ubuntu-libxml2.debian.tar.xz
RUN sed -i 's/^Types: deb$/Types: deb deb-src/' /etc/apt/sources.list.d/debian.sources \
 && apt-get update \
 && apt-get install -y --no-install-recommends build-essential debhelper liblzma-dev pkgconf rename zlib1g-dev \
 && mkdir /build /out \
 && cd /build \
 && apt-get source libxml2=2.12.7+dfsg+really2.9.14-2.1+deb13u3 \
 && cd libxml2-*/ \
 && tar -xOf /tmp/ubuntu-libxml2.debian.tar.xz debian/patches/CVE-2026-6653.patch > debian/patches/CVE-2026-6653.patch \
 && patch --batch --fuzz=0 -p1 < debian/patches/CVE-2026-6653.patch \
 && printf '%s\n' \
    'libxml2 (2.12.7+dfsg+really2.9.14-2.1+deb13u3+princeamd1) trixie; urgency=high' \
    '' '  * Backport the Canonical fix for CVE-2026-6653 (USN-8456-1).' '' \
    ' -- Deon Thomas <deon.thomas@invernisoft.com>  Thu, 19 Nov 2026 00:00:00 +0000' '' \
    > /tmp/libxml2-changelog \
 && cat debian/changelog >> /tmp/libxml2-changelog \
 && mv /tmp/libxml2-changelog debian/changelog \
 && dpkg-buildpackage --build=any -Pnopython -us -uc -j4 \
 && cp ../libxml2_*.deb ../libxml2-dev_*.deb ../libxml2-utils_*.deb /out/

# npm 10 bundles cross-spawn 7.0.6 (CVE-2026-137197, CVE-2026-137199); see
# scripts/patch-npm-cross-spawn.sh.
FROM scratch AS cross-spawn
ADD --checksum=sha256:0410553aef3843250cad63603c4d808217ac1ed9f16381879b8617696f64c101 \
    https://registry.npmjs.org/cross-spawn/-/cross-spawn-7.1.2.tgz \
    /cross-spawn.tgz

FROM serversideup/php:8.4.28-fpm-trixie@sha256:e2bfc57e78b8e28acfd9bd0a6dbe44eefe9d4db5522308b3e9684f2ff323e377 AS php-fpm

MAINTAINER Deon Thomas "deon.thomas@invernisoft.com"

# Switch to root to install packages and extensions
USER root
# Fixed runtime packages; fail the build if a security version is unavailable.
RUN apt-get update \
 && apt-get install -y --no-install-recommends apt zlib1g libopenexr-3-1-30 linux-libc-dev \
 && dpkg --compare-versions "$(dpkg-query -W -f='${Version}' apt)" ge '3.0.4' \
 && dpkg --compare-versions "$(dpkg-query -W -f='${Version}' zlib1g)" ge '1:1.3.dfsg+really1.3.1-1+deb13u1' \
 && dpkg --compare-versions "$(dpkg-query -W -f='${Version}' libopenexr-3-1-30)" ge '3.2.12-1~deb13u1' \
 && dpkg --compare-versions "$(dpkg-query -W -f='${Version}' linux-libc-dev)" ge '6.12.115-1' \
 && rm -rf /var/lib/apt/lists/*


# Install system dependencies
# We install Node.js 20 as requested in the original file
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        gnupg \
        curl \
        ca-certificates \
        unzip \
        git \
        openssh-client \
        mariadb-client \
        pdftk \
    && mkdir -p /etc/apt/keyrings \
    && curl -fsSL https://deb.nodesource.com/gpgkey/nodesource-repo.gpg.key | gpg --dearmor -o /etc/apt/keyrings/nodesource.gpg \
    && echo "deb [signed-by=/etc/apt/keyrings/nodesource.gpg] https://deb.nodesource.com/node_22.x nodistro main" > /etc/apt/sources.list.d/nodesource.list \
    && apt-get update \
    && apt-get install -y nodejs \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# Install PHP extensions using the included helper script
# This handles dependencies automatically (e.g. libmagickwand for imagick)
# serversideup/php includes install-php-extensions
# PECL REST info.xml is currently 404, so PECL-only extensions are installed
# from GitHub tags. redis is already provided by the base image.
RUN install-php-extensions \
    Imagick/imagick@3.8.1 \
    igbinary/igbinary@3.2.16 \
    msgpack/msgpack-php@v3.0.1 \
    gd \
    intl \
    exif \
    bcmath

# zstd: pecl.php.net/get returns 500 and the GitHub tarball lacks the bundled
# zstd submodule, so build it from source against the system libzstd.
RUN apt-get update \
    && apt-get install -y --no-install-recommends $PHPIZE_DEPS libzstd-dev \
    && curl -fsSL https://github.com/kjdev/php-ext-zstd/archive/refs/tags/0.18.0.tar.gz | tar -xz -C /tmp \
    && cd /tmp/php-ext-zstd-0.18.0 \
    && phpize \
    && ./configure --with-libzstd \
    && make -j"$(nproc)" \
    && make install \
    && docker-php-ext-enable zstd \
    && cd / \
    && rm -rf /tmp/php-ext-zstd-0.18.0 \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# Configure PHP settings
# We use environment variables supported by serversideup/php where available
ENV PHP_MEMORY_LIMIT=2048M
ENV PHP_MAX_EXECUTION_TIME=1200
ENV PHP_OPCACHE_ENABLE=1
ENV PHP_FPM_CHILD_PROCESS_USER=thomas
ENV PHP_FPM_CHILD_PROCESS_GROUP=thomas

# For settings that might not have direct ENV mapping or to ensure specific values,
# we write to a custom INI file.
RUN echo "upload_max_filesize = 128M" > /usr/local/etc/php/conf.d/custom-upload.ini \
    && echo "post_max_size = 128M" >> /usr/local/etc/php/conf.d/custom-upload.ini \
    && echo "date.timezone = America/Guyana" > /usr/local/etc/php/conf.d/custom-timezone.ini

# Create the user thomas with UID 1000 and GID 1000
RUN groupadd -g 1000 thomas \
    && useradd -u 1000 -g thomas -m -s /bin/bash thomas

# Configure PHP-FPM pool settings
# Modify the existing pool configuration to set user/group (preserves listen = 9000 and other defaults)
# The base image provides a full config with listen = 9000 and ping.response, we just need to uncomment and set user/group
RUN sed -i 's/^;user = www-data/user = thomas/' /usr/local/etc/php-fpm.d/docker-php-serversideup-pool.conf \
    && sed -i 's/^;group = www-data/group = thomas/' /usr/local/etc/php-fpm.d/docker-php-serversideup-pool.conf

# Install Composer
RUN php -r "readfile('https://getcomposer.org/installer');" | php -- --install-dir=/usr/bin/ --filename=composer

# Preserve the existing session upload progress setting.
RUN echo "session.upload_progress.enabled = 0" > /usr/local/etc/php/conf.d/zz-session-security.ini

# Keep the r5 package fixes and install the rebuilt libxml2 with package metadata.
RUN --mount=type=bind,from=libxml2-backport,source=/out,target=/tmp/libxml2-packages \
    set -eu; \
    apt-get update; \
    apt-get upgrade -y --with-new-pkgs; \
    apt-get install -y --no-install-recommends libpq5; \
    dpkg --compare-versions "$(dpkg-query -W -f='${Version}' libpq5)" ge '17.12-0+deb13u1'; \
    for package in mariadb-client mariadb-client-core mariadb-common libmariadb3; do \
        dpkg --compare-versions "$(dpkg-query -W -f='${Version}' "$package")" ge '1:11.8.9+ds-0+deb13u1'; \
    done; \
    set -- /tmp/libxml2-packages/libxml2_*.deb; \
    for package in libxml2-dev libxml2-utils; do \
        if [ "$(dpkg-query -W -f='${db:Status-Status}' "$package" 2>/dev/null || true)" = installed ]; then \
            set -- "$@" /tmp/libxml2-packages/"${package}"_*.deb; \
        fi; \
    done; \
    apt-get install -y --no-install-recommends "$@"; \
    rm -rf /var/lib/apt/lists/*

# Keep this after the last step that installs or upgrades nodejs.
RUN --mount=type=bind,from=cross-spawn,source=/cross-spawn.tgz,target=/tmp/cross-spawn.tgz \
    --mount=type=bind,source=scripts/patch-npm-cross-spawn.sh,target=/tmp/patch-npm-cross-spawn.sh \
    sh /tmp/patch-npm-cross-spawn.sh /tmp/cross-spawn.tgz 7.1.1 \
 && rm -rf /root/.npm

# Set default user to root
USER root

# Set the default shell to bash
SHELL ["/bin/bash", "-c"]

# Copy entrypoint script and make it executable
COPY docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh
RUN chmod +x /usr/local/bin/docker-entrypoint.sh

# Set entrypoint (CMD becomes arguments to entrypoint)
ENTRYPOINT ["/usr/local/bin/docker-entrypoint.sh"]
CMD [ "php-fpm", "-F", "--pid", "/var/run/php-fpm.pid", "-y", "/usr/local/etc/php-fpm.conf" ]
