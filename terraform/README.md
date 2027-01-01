# LabChartをECSで動かすTerraform

学習用の環境を1つ作ります。**動かしている間は1日あたり約4ドルかかる見込みです。使い終わったら必ず「7. 削除」を行ってください。** 既存のEC2とRDSには触りません。

```
自分のIP → ALB（パブリック） → ECSタスク: nginx + PHP-FPM（プライベート） → RDS MariaDB（プライベート）
                                 └→ NAT Gateway → ECR、CloudWatch Logs、Secrets Manager
```

| ファイル | 中身 |
| --- | --- |
| `network.tf` | VPC、サブネット、NAT Gateway |
| `security_groups.tf` | どこからどこへ通信してよいか |
| `alb.tf` | ロードバランサーとヘルスチェック |
| `ecr.tf` | イメージの置き場所 |
| `ecs.tf` | タスク定義とサービス |
| `rds.tf` | データベース |
| `secrets.tf` | `APP_KEY`などの秘密の値 |
| `iam.tf` | 実行ロールとタスクロール |

## 準備

Terraform 1.11以上、AWS CLI v2、Dockerを使います。コマンドはbash（WindowsではWSL）用です。

```sh
aws sts get-caller-identity   # 自分のAWSアカウントの番号が出ることを確認
cd terraform
cp terraform.tfvars.example terraform.tfvars
curl https://checkip.amazonaws.com   # 出たIPを terraform.tfvars の allowed_cidrs に書く
terraform init
```

`terraform init`で作られる`.terraform.lock.hcl`は、コミットしてください。

## 1. 入れ物を作る

`desired_count = 0`のまま実行します。タスクはまだ起動しません。

```sh
terraform plan    # 何が作られるかを読む。この時点では何も作られない
terraform apply   # 内容を確かめて yes。ここから費用がかかる
```

## 2. イメージを登録する

```sh
TAG=v1
REGION=$(terraform output -raw region)
aws ecr get-login-password --region $REGION \
  | docker login --username AWS --password-stdin $(terraform output -raw ecr_registry)

for t in php nginx; do
  REPO=$(terraform output -raw ecr_$t)
  docker build --platform linux/amd64 -f ../docker-config/ecs/Dockerfile --target $t -t $REPO:$TAG ..
  docker push $REPO:$TAG
done
```

## 3. DBを用意する

```sh
run_task() {
  ARN=$(aws ecs run-task --region $REGION --launch-type FARGATE \
    --cluster $(terraform output -raw cluster) \
    --task-definition $(terraform output -raw migrate_task) \
    --network-configuration "$(terraform output -raw run_task_network)" \
    "$@" --query 'tasks[0].taskArn' --output text)
  aws ecs wait tasks-stopped --region $REGION --cluster $(terraform output -raw cluster) --tasks $ARN
  aws ecs describe-tasks --region $REGION --cluster $(terraform output -raw cluster) --tasks $ARN \
    --query 'tasks[0].{exitCode:containers[0].exitCode,reason:stoppedReason}'
}

# テーブルを作る。exitCode が 0 なら成功
run_task

# 初期データを入れる（最初の1回だけ）
run_task --overrides '{"containerOverrides":[{"name":"migrate","command":["php","artisan","db:seed","--force"]}]}'
```

失敗したときは、CloudWatch Logsの`/ecs/labchart-ecs/migrate`を見ます。

## 4. アプリを起動する

`terraform.tfvars`の`desired_count`を`1`にして、もう一度`terraform apply`を実行します。

```sh
aws ecs wait services-stable --region $REGION \
  --cluster $(terraform output -raw cluster) --services $(terraform output -raw service)
terraform output url   # ブラウザで開く
```

管理者（`admin@example.com`）のパスワードは、次のコマンドで確認します。

```sh
aws secretsmanager get-secret-value --region $REGION \
  --secret-id $(terraform output -raw app_secret) --query SecretString --output text
```

HTTPで動かすため、ほかで使っているパスワードや個人情報は入力しないでください。Googleログインは使えません。

## 5. 新しい版に入れ替える

`TAG`を`v2`に変えて「2」を行い、`terraform.tfvars`の`image_tag`も`v2`にして`terraform apply`を実行します。

## 6. 困ったとき

- **画面が開かない**: 自宅のIPが変わった可能性があります。`allowed_cidrs`を直して`terraform apply`を実行します
- **503が出る**: 動いているタスクがありません。ECSコンソールでサービスの「イベント」を見ます
- **タスクがすぐ止まる**: ECSコンソールの「停止理由」と、`/ecs/labchart-ecs/php`のログを見ます

## 7. 削除

```sh
terraform destroy
```

DBのデータも消えます。終わったら、`terraform state list`に何も出ないことを確認してください。

## この構成で割り切っていること

| 割り切り | 本番での形 |
| --- | --- |
| HTTPのみ、接続元を自分のIPに限定 | 独自ドメイン、ACMの証明書、HTTPS |
| タスク1つ、RDSは1台 | タスク2つ以上、RDSはマルチAZ |
| NAT Gatewayは1台 | AZごとに1台 |
| stateは手元のファイル | S3に保管し、同時実行を防ぐ |
| アプリがDBの管理用ユーザーで接続 | 権限を絞った専用ユーザー |
| RDSが7日ごとにパスワードを変えると、タスクの入れ替えが必要 | 変更にあわせて自動で入れ替える |
