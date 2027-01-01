#!/bin/sh
set -e

# 環境変数（Secrets Managerの値を含む）は起動時に決まるため、ここで設定をまとめる
php artisan optimize >/dev/null

# exec で置き換え、ECSの停止シグナルがPHP-FPMに直接届くようにする
exec "$@"
