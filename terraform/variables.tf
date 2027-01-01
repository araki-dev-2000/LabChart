variable "region" {
  description = "AWSのリージョン"
  type        = string
  default     = "ap-northeast-1"
}

variable "name" {
  description = "リソース名の先頭に付ける名前"
  type        = string
  default     = "labchart-ecs"
}

variable "allowed_cidrs" {
  description = "ALBに接続できるIPアドレス。自分のIPを 203.0.113.10/32 の形で書く"
  type        = list(string)

  validation {
    condition     = length(var.allowed_cidrs) > 0 && alltrue([for c in var.allowed_cidrs : can(cidrhost(c, 0)) && !endswith(c, "/0")])
    error_message = "自分のIPを 203.0.113.10/32 の形で書いてください。HTTPのため、全体への公開（/0）はできません。"
  }
}

variable "image_tag" {
  description = "動かすイメージのタグ。同じタグの上書きはできないので、作り直すたびに変える"
  type        = string
  default     = "v1"
}

variable "desired_count" {
  description = "動かすタスクの数。イメージを登録するまでは0にしておく"
  type        = number
  default     = 0
}
