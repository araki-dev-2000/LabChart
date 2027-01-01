# イメージの置き場所。PHPとnginxで1つずつ
resource "aws_ecr_repository" "app" {
  for_each = toset(["php", "nginx"])

  name                 = "${var.name}/${each.key}"
  image_tag_mutability = "IMMUTABLE" # タグの上書きを禁じ、どのコードが動いているかを確かにする
  force_delete         = true        # 学習用。イメージが残っていても削除できるようにする

  image_scanning_configuration {
    scan_on_push = true
  }
}
