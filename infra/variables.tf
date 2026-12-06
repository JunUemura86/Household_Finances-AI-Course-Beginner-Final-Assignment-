# 外から渡す値の一覧
# 本物の値は terraform.tfvars に書く（リポジトリには入れない：D-9 3-2）。見本は terraform.tfvars.example

variable "region" {
  description = "AWS のリージョン（東京）"
  type        = string
  default     = "ap-northeast-1"
}

variable "home_ip" {
  description = "SSH で EC2 に入ってよい、自分の家の IP アドレス（例：203.0.113.10）"
  type        = string

  validation {
    condition     = can(regex("^\\d{1,3}(\\.\\d{1,3}){3}$", var.home_ip))
    error_message = "home_ip は 203.0.113.10 のような形で書いてください（/32 は付けない）"
  }
}

variable "ssh_public_key_path" {
  description = "EC2 に登録する SSH の公開鍵の場所"
  type        = string
  default     = "~/.ssh/household_finances_ed25519.pub"
}

variable "db_username" {
  description = "RDS（MySQL）の管理者の名前"
  type        = string
  default     = "admin"
}

variable "db_password" {
  description = "RDS（MySQL）の管理者のパスワード（8文字以上。/ @ \" と空白は使えない）"
  type        = string
  sensitive   = true

  validation {
    condition     = length(var.db_password) >= 8 && !can(regex("[/@\" ]", var.db_password))
    error_message = "db_password は8文字以上で、/ @ \" と空白を含めないでください"
  }
}
