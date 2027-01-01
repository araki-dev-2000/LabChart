resource "aws_lb" "main" {
  name               = var.name
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets            = [for s in aws_subnet.public : s.id]

  drop_invalid_header_fields = true
}

resource "aws_lb_target_group" "app" {
  name        = var.name
  vpc_id      = aws_vpc.main.id
  port        = 80
  protocol    = "HTTP"
  target_type = "ip" # Fargateのタスクは、インスタンスではなくIPで登録する

  # 切り離すタスクが、処理中のリクエストを終えるのを待つ秒数（標準は300秒）
  deregistration_delay = 30

  health_check {
    path                = "/up" # DBは見ない。DBの障害でタスクが再起動を繰り返すのを防ぐ
    matcher             = "200"
    interval            = 15
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }
}

# 独自ドメインと証明書がないためHTTP。そのぶん接続元を自分のIPに限る
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.main.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app.arn
  }
}
