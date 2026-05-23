FROM php:8.1-apache

# Install required PHP extensions
RUN apt-get update && apt-get install -y \
        libpng-dev \
        libjpeg-dev \
        libfreetype6-dev \
        libzip-dev \
        libicu-dev \
        libonig-dev \
        gettext \
        unzip \
        zlib1g-dev \
        curl \
    && docker-php-ext-configure gd --with-freetype --with-jpeg \
    && docker-php-ext-install -j$(nproc) \
        gd \
        mysqli \
        pdo_mysql \
        zip \
        gettext \
        mbstring \
        intl \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# Enable Apache mod_rewrite
RUN a2enmod rewrite

# Copy custom PHP configuration
COPY docker/php.ini /usr/local/etc/php/conf.d/frontaccounting.ini

# Set working directory
WORKDIR /var/www/html

# Copy application files
COPY . .

# ── Download Spanish (es_MX) language pack from the FA repository ─────────────
# Optional step — build succeeds even if the FA repo is unreachable.
# The entrypoint setup script will enable Spanish automatically if the files
# are present; otherwise it prints a note to install it via the admin panel.
RUN mkdir -p /var/www/html/lang/es_MX/LC_MESSAGES \
    && curl -fsSL --max-time 30 \
         "http://anonymous:password@repo.frontaccounting.eu/2.4/Release.gz" \
         -o /tmp/Release.gz 2>/dev/null \
    && gunzip /tmp/Release.gz \
    && ES_PKG=$(awk '/^Language: es_MX/{f=1} f && /^Filename:/{print $2; exit}' /tmp/Release) \
    && if [ -n "$ES_PKG" ]; then \
         curl -fsSL --max-time 60 \
              "http://anonymous:password@repo.frontaccounting.eu/2.4/${ES_PKG}.pkg" \
              -o /tmp/es_MX.pkg \
         && mkdir -p /tmp/es_MX_pkg \
         && tar -xzf /tmp/es_MX.pkg -C /tmp/es_MX_pkg 2>/dev/null || true \
         && find /tmp/es_MX_pkg -name "*.mo" -exec cp {} /var/www/html/lang/es_MX/LC_MESSAGES/ \; \
         && find /tmp/es_MX_pkg -name "*.po" -exec cp {} /var/www/html/lang/es_MX/LC_MESSAGES/ \; \
         && echo "[build] Spanish (es_MX) language pack installed." \
         ; \
       fi \
    && rm -f /tmp/Release.gz /tmp/Release /tmp/es_MX.pkg \
    && rm -rf /tmp/es_MX_pkg \
    || echo "[build] Spanish language pack unavailable (FA repo unreachable) — install via admin panel."

# ── Set permissions ───────────────────────────────────────────────────────────
RUN chown -R www-data:www-data /var/www/html \
    && chmod -R 755 /var/www/html \
    # config_db.php must be writable by the installer
    && touch /var/www/html/config_db.php \
    && chown www-data:www-data /var/www/html/config_db.php \
    # company/0 and its subdirectories must be writable
    && mkdir -p /var/www/html/company/0/images \
               /var/www/html/company/0/pdf_files \
               /var/www/html/company/0/backup \
               /var/www/html/company/0/js_cache \
    && chown -R www-data:www-data /var/www/html/company \
    && chmod -R 775 /var/www/html/company \
    # tmp is used for VARLIB_PATH and VARLOG_PATH (errors.log)
    && mkdir -p /var/www/html/tmp \
    && chown -R www-data:www-data /var/www/html/tmp \
    && chmod -R 775 /var/www/html/tmp \
    # lang dir must be writable so installed_languages.inc can be written
    && chown -R www-data:www-data /var/www/html/lang \
    && chmod -R 775 /var/www/html/lang

COPY docker/entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

EXPOSE 80

ENTRYPOINT ["/entrypoint.sh"]
CMD ["apache2-foreground"]
