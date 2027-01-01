# ECS (Fargate) 用。コード・依存・画面のビルド結果をすべてイメージに入れる。
#   docker build -f docker-config/ecs/Dockerfile --target php   -t labchart-php   .
#   docker build -f docker-config/ecs/Dockerfile --target nginx -t labchart-nginx .

# --- PHPの依存 ---
FROM composer:2 AS vendor
WORKDIR /app
COPY src/composer.json src/composer.lock ./
# composerイメージのPHPは実行用と版が違うため、PHPの版と拡張は実行用イメージの側で検査する
RUN composer install --no-dev --no-scripts --no-autoloader --prefer-dist --no-interaction --ignore-platform-reqs
COPY src/ ./
RUN composer dump-autoload --no-dev --optimize --no-scripts

# --- 画面のビルド ---
FROM node:22-alpine AS assets
WORKDIR /app
COPY src/package.json src/package-lock.json ./
RUN npm ci
COPY src/ ./
RUN npm run build

# --- 実行用: PHP-FPM ---
FROM php:8.4-fpm AS php
# opcache はこのイメージに含まれているかをビルド時に判定する
RUN docker-php-ext-install pdo_mysql \
    && (php -m | grep -qi opcache || docker-php-ext-install opcache)
COPY docker-config/ecs/php.ini /usr/local/etc/php/php.ini
COPY docker-config/ecs/fpm.conf /usr/local/etc/php-fpm.d/zz-labchart.conf
COPY docker-config/ecs/entrypoint.sh /usr/local/bin/entrypoint.sh

WORKDIR /var/www
COPY --from=vendor /app ./
COPY --from=assets /app/public/build ./public/build
RUN --mount=type=bind,from=composer:2,source=/usr/bin/composer,target=/usr/local/bin/composer \
    composer check-platform-reqs --no-dev
RUN chmod +x /usr/local/bin/entrypoint.sh \
    && php artisan package:discover --ansi \
    && chown -R www-data:www-data storage bootstrap/cache

# ログはファイルに書かず、JSONで標準エラー出力に出す
ENV LOG_CHANNEL=stderr \
    LOG_STDERR_FORMATTER=Monolog\\Formatter\\JsonFormatter

USER www-data
ENTRYPOINT ["entrypoint.sh"]
CMD ["php-fpm"]

# --- 実行用: nginx ---
FROM nginx:1.28-alpine AS nginx
COPY docker-config/ecs/nginx.conf /etc/nginx/conf.d/default.conf
COPY src/public /var/www/public
COPY --from=assets /app/public/build /var/www/public/build
