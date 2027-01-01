resource "aws_cloudwatch_log_group" "app" {
  for_each = toset(["php", "nginx", "migrate"])

  name              = "/ecs/${var.name}/${each.key}"
  retention_in_days = 7
}

resource "aws_ecs_cluster" "main" {
  name = var.name
}

locals {
  images = { for k, r in aws_ecr_repository.app : k => "${r.repository_url}:${var.image_tag}" }

  # 秘密でない設定。今までの .env にあたる
  app_environment = [
    for k, v in {
      APP_NAME      = "LabChart"
      APP_ENV       = "production"
      APP_DEBUG     = "false"
      APP_URL       = "http://${aws_lb.main.dns_name}"
      LOG_LEVEL     = "info"
      DB_CONNECTION = "mariadb"
      DB_HOST       = aws_db_instance.main.address
      DB_DATABASE   = aws_db_instance.main.db_name
    } : { name = k, value = v }
  ]

  # 秘密の設定。書くのは保管場所だけで、値は起動時に実行ロールが取りに行く
  db_secret_arn = aws_db_instance.main.master_user_secret[0].secret_arn
  app_secrets = [
    { name = "APP_KEY", valueFrom = "${aws_secretsmanager_secret.app.arn}:APP_KEY::" },
    { name = "DB_USERNAME", valueFrom = "${local.db_secret_arn}:username::" },
    { name = "DB_PASSWORD", valueFrom = "${local.db_secret_arn}:password::" },
  ]

  log_configuration = {
    for k, g in aws_cloudwatch_log_group.app : k => {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = g.name
        "awslogs-region"        = var.region
        "awslogs-stream-prefix" = "ecs"
      }
    }
  }
}

# 画面を返すタスク。nginxとPHP-FPMは同じタスクに入り、127.0.0.1で通信する
resource "aws_ecs_task_definition" "app" {
  family                   = "${var.name}-app"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 512
  memory                   = 1024
  execution_role_arn       = aws_iam_role.execution.arn
  task_role_arn            = aws_iam_role.task.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64" # 手元のPCでそのまま作れる形式に合わせる
  }

  container_definitions = jsonencode([
    {
      name             = "nginx"
      image            = local.images["nginx"]
      essential        = true
      portMappings     = [{ containerPort = 80, protocol = "tcp" }]
      dependsOn        = [{ containerName = "php", condition = "START" }]
      logConfiguration = local.log_configuration["nginx"]
    },
    {
      name             = "php"
      image            = local.images["php"]
      essential        = true
      environment      = local.app_environment
      secrets          = local.app_secrets
      logConfiguration = local.log_configuration["php"]
    },
  ])

  depends_on = [aws_secretsmanager_secret_version.app]
}

# DBの更新用。サービスにはせず、デプロイの前に1回だけ動かす
resource "aws_ecs_task_definition" "migrate" {
  family                   = "${var.name}-migrate"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 256
  memory                   = 512
  execution_role_arn       = aws_iam_role.execution.arn
  task_role_arn            = aws_iam_role.task.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  container_definitions = jsonencode([
    {
      name        = "migrate"
      image       = local.images["php"]
      essential   = true
      command     = ["php", "artisan", "migrate", "--force"]
      environment = local.app_environment
      # 管理者の初期パスワードは、初期データを入れるこのタスクにだけ渡す
      secrets = concat(local.app_secrets, [
        { name = "SEED_ADMIN_PASSWORD", valueFrom = "${aws_secretsmanager_secret.app.arn}:SEED_ADMIN_PASSWORD::" },
      ])
      logConfiguration = local.log_configuration["migrate"]
    },
  ])

  depends_on = [aws_secretsmanager_secret_version.app]
}

resource "aws_ecs_service" "app" {
  name            = "${var.name}-app"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.app.arn
  desired_count   = var.desired_count
  launch_type     = "FARGATE"

  enable_execute_command            = true
  health_check_grace_period_seconds = 60

  # 新しいタスクが正常になってから古いタスクを止める
  deployment_minimum_healthy_percent = 100
  deployment_maximum_percent         = 200

  # 新しいタスクが起動に失敗し続けたら、前の版に自動で戻す
  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  network_configuration {
    subnets          = [for s in aws_subnet.private : s.id]
    security_groups  = [aws_security_group.app.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.app.arn
    container_name   = "nginx"
    container_port   = 80
  }

  # リスナーより先に作ると、ターゲットグループがALBにつながっておらず失敗する
  depends_on = [
    aws_lb_listener.http,
    aws_iam_role_policy.execution_secrets,
    aws_iam_role_policy_attachment.execution,
  ]
}
