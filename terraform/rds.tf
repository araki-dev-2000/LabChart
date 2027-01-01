resource "aws_db_subnet_group" "main" {
  name       = var.name
  subnet_ids = [for s in aws_subnet.private : s.id]
}

resource "aws_db_instance" "main" {
  identifier = var.name

  engine         = "mariadb"
  engine_version = "11.4"
  instance_class = "db.t4g.micro"

  allocated_storage = 20
  storage_type      = "gp3"
  storage_encrypted = true

  db_name  = "labchart"
  username = "labchart"

  # パスワードはRDSが作り、Secrets Managerに保管する。Terraformは値を知らない。
  # 標準で7日ごとに変わる。タスクは起動時に値を受け取るので、変わった後は入れ替えが必要
  manage_master_user_password = true

  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.db.id]
  publicly_accessible    = false

  # ここから下は学習用。本番では、待機系の用意と削除の防止が必要
  multi_az                = false
  backup_retention_period = 1
  skip_final_snapshot     = true
  deletion_protection     = false
  apply_immediately       = true
}
