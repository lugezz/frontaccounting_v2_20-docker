FROM php:8.1-apache

# Install required PHP extensions
RUN apt-get update && apt-get install -y \
        libpng-dev \
        libjpeg-dev \
        libfreetype6-dev \
        libzip-dev \
        libgettext-ocaml-dev \
        gettext \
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

# Set permissions: web server user (www-data) must own writable paths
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
    && chmod -R 775 /var/www/html/tmp

COPY docker/entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

EXPOSE 80

ENTRYPOINT ["/entrypoint.sh"]
CMD ["apache2-foreground"]
