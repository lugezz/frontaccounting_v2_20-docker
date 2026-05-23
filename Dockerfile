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
        locales \
        unzip \
        zlib1g-dev \
    && docker-php-ext-configure gd --with-freetype --with-jpeg \
    && docker-php-ext-install -j$(nproc) \
        gd \
        mysqli \
        pdo_mysql \
        zip \
        gettext \
        mbstring \
        intl \
    # Generate the es_MX locale so FA's setlocale() call succeeds
    && echo "es_MX ISO-8859-1" >> /etc/locale.gen \
    && locale-gen \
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

# ── Move Spanish (es_MX) from install/lang/ into lang/ and drop install/ ──────
# install/lang/es_MX ships with the FA source tree (compiled es_MX.mo already
# present) — no network download needed.  We copy it before wiping install/.
RUN cp -r /var/www/html/install/lang/es_MX /var/www/html/lang/ \
    && rm -rf /var/www/html/install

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
