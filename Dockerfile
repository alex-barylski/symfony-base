##########################################################################################
# Stage 1: Base - Shared foundation for all environments                                #
##########################################################################################

FROM dunglas/frankenphp:latest AS base

# Install PHP extensions needed for Symfony
RUN install-php-extensions \
    pdo_pgsql \
    pgsql \
    intl \
    zip \
    opcache \
    apcu

# Install system dependencies
RUN apt-get update && apt-get install -y --no-install-recommends \
    git \
    unzip \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

# Install Composer
COPY --from=composer:2 /usr/bin/composer /usr/bin/composer

# Copy composer files first for better layer caching
COPY symfony/composer.json /app/

# Install production dependencies only (no dev)
RUN composer install --no-dev --no-interaction --no-progress --optimize-autoloader --no-scripts

# Copy application files
COPY symfony/bin/ /app/bin/
COPY symfony/config/ /app/config/
COPY symfony/public/ /app/public/
COPY symfony/src/ /app/src/
COPY symfony/templates/ /app/templates/
COPY symfony/translations/ /app/translations/
COPY symfony/.env /app/.env

# Copy server configuration
COPY Caddyfile /etc/caddy/Caddyfile

# Create var directories with proper permissions
RUN mkdir -p /app/var/cache /app/var/log && \
    chown -R www-data:www-data /app/var

##########################################################################################
# Stage 2: Development - Full dev environment with all dependencies                     #
##########################################################################################

FROM base AS dev

# Install ALL dependencies including dev
RUN composer install --no-interaction --prefer-dist

# Copy development-specific files that exist in symfony directory
COPY symfony/.env.dev /app/.env.local
COPY symfony/tests/ /app/tests/
COPY symfony/phpunit.dist.xml /app/phpunit.dist.xml
COPY symfony/migrations/ /app/migrations/
COPY symfony/assets/ /app/assets/
COPY symfony/importmap.php /app/importmap.php

# Set development environment variables
ENV APP_ENV=dev
ENV APP_DEBUG=1
ENV PORT=8080

# Expose port
EXPOSE 8080

# Start FrankenPHP
CMD ["frankenphp", "run", "--config", "/etc/caddy/Caddyfile"]

##########################################################################################
# Stage 3: Test - Optimized for running automated tests                                 #
##########################################################################################

FROM base AS test

# Install ALL dependencies including dev (needed for PHPUnit)
RUN composer install --no-interaction --prefer-dist

# Copy test files
COPY symfony/.env.test /app/.env.test
COPY symfony/tests/ /app/tests/
COPY symfony/phpunit.dist.xml /app/phpunit.dist.xml
COPY symfony/migrations/ /app/migrations/

# Set test environment variables
ENV APP_ENV=test
ENV APP_DEBUG=0

# Create test database structure
RUN mkdir -p /app/var/cache/test /app/var/log && \
    chown -R www-data:www-data /app/var

# Default command runs PHPUnit
CMD ["php", "bin/phpunit"]

##########################################################################################
# Stage 4: Production - Lean, optimized, hardened for deployment                        #
##########################################################################################

FROM dunglas/frankenphp:latest AS prod

# Install only production PHP extensions
RUN install-php-extensions \
    pdo_pgsql \
    pgsql \
    intl \
    zip \
    opcache \
    apcu

# Production environment variables
ENV APP_ENV=prod
ENV APP_DEBUG=0
ENV PHP_OPCACHE_ENABLE=1
ENV PHP_OPCACHE_VALIDATE_TIMESTAMPS=0
ENV PORT=8080

WORKDIR /app

# Copy production dependencies from base (no dev packages)
COPY --from=base /app/vendor /app/vendor
COPY --from=base /app/bin /app/bin
COPY --from=base /app/config /app/config
COPY --from=base /app/public /app/public
COPY --from=base /app/src /app/src
COPY --from=base /app/templates /app/templates
COPY --from=base /app/translations /app/translations
COPY --from=base /app/.env /app/.env

# Copy composer files (needed for autoloader)
COPY symfony/composer.json symfony/composer.lock /app/

# Copy Caddyfile
COPY Caddyfile /etc/caddy/Caddyfile

# Copy Composer for potential runtime use
COPY --from=composer:2 /usr/bin/composer /usr/bin/composer

# Create var directories with proper permissions
RUN mkdir -p /app/var/cache /app/var/log && \
    chown -R www-data:www-data /app/var /app/public

# Warm up Symfony cache for production
RUN APP_ENV=prod php bin/console cache:clear --no-warmup && \
    APP_ENV=prod php bin/console cache:warmup

# Remove test artifacts
RUN rm -rf /app/tests /app/phpunit.dist.xml || true

# Expose port
EXPOSE 8080

# Start FrankenPHP
CMD ["frankenphp", "run", "--config", "/etc/caddy/Caddyfile"]
