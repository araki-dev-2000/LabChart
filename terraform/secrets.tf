# ephemeral と _wo（write-only）を使うと、値がstateファイルに残らない
ephemeral "random_password" "app_key" {
  length = 32 # LaravelのAES-256は32バイトの鍵を使う
}

ephemeral "random_password" "seed_admin" {
  length  = 20
  special = false
}

resource "aws_secretsmanager_secret" "app" {
  name                    = "${var.name}/app"
  description             = "LabChart application secrets"
  recovery_window_in_days = 0 # 学習用。削除後すぐに同じ名前で作り直せるようにする
}

resource "aws_secretsmanager_secret_version" "app" {
  secret_id = aws_secretsmanager_secret.app.id

  secret_string_wo = jsonencode({
    APP_KEY             = "base64:${base64encode(ephemeral.random_password.app_key.result)}"
    SEED_ADMIN_PASSWORD = ephemeral.random_password.seed_admin.result
  })
  secret_string_wo_version = 1 # この数字を変えたときだけ、新しい値に置き換わる
}
