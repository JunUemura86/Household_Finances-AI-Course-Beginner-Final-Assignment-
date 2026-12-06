# 課題の確認のために、AWS に EC2（Rails）と RDS（MySQL）を作る設定（D-9 3-1・3-2）
# 使い方は README の「AWS に載せる」。作る前に費用を確かめ、終わったら terraform destroy で消す

terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # Terraform の記録（state）は自分の PC の中に置く。S3 は課題の決まりで使えないため（D-9 3-2）
}

provider "aws" {
  region = var.region

  # 作ったものすべてに名札を付け、AWS の画面で見分けやすくする
  default_tags {
    tags = {
      Project = "household-finances"
    }
  }
}

# ---------------------------------------------------------------
# ネットワーク：AWS が最初から用意している既定の VPC を使う（D-9 3-2）
# ---------------------------------------------------------------

data "aws_vpc" "default" {
  default = true
}

# ---------------------------------------------------------------
# EC2 に使う OS：Amazon Linux 2023 の最新版（t4g 用の arm64）
# ---------------------------------------------------------------

data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-kernel-*-arm64"]
  }

  filter {
    name   = "architecture"
    values = ["arm64"]
  }
}

# ---------------------------------------------------------------
# SSH の鍵：自分の PC の公開鍵を登録する
# ---------------------------------------------------------------

resource "aws_key_pair" "app" {
  key_name   = "household-finances"
  public_key = file(pathexpand(var.ssh_public_key_path))
}

# ---------------------------------------------------------------
# EC2 の入口の決まり（D-9 2-4・3-2）
# 80・443 はだれでも。22（SSH）は自分の家の IP アドレスだけ
# ---------------------------------------------------------------

resource "aws_security_group" "app" {
  name        = "household-finances-app"
  description = "EC2: HTTP/HTTPS from anywhere, SSH from home only"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description = "HTTP (certificate and redirect to HTTPS)"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "HTTPS"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "SSH from home"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["${var.home_ip}/32"]
  }

  # EC2 から外へ出る通信（Docker の部品の取得、Let's Encrypt、RDS など）はすべて許す
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# ---------------------------------------------------------------
# EC2：Rails・nginx・certbot を Docker で動かす（D-9 3-2）
# ---------------------------------------------------------------

resource "aws_instance" "app" {
  ami                    = data.aws_ami.al2023.id
  instance_type          = "t4g.small"
  key_name               = aws_key_pair.app.key_name
  vpc_security_group_ids = [aws_security_group.app.id]

  # 公開用の IP アドレスを付ける（EC2 を止めると変わるので、確認のあいだは止めない：D-9 2-4）
  associate_public_ip_address = true

  root_block_device {
    volume_size = 20
    volume_type = "gp3"
    # EC2 を消すときに、ディスクも一緒に消す（消し残しで料金がかからないように）
    delete_on_termination = true
  }

  # 起動したときに、Docker と git を自動で入れる
  user_data = file("${path.module}/user_data.sh")

  tags = {
    Name = "household-finances-app"
  }
}

# ---------------------------------------------------------------
# RDS の入口の決まり：3306（MySQL）は EC2 からだけ（D-9 3-2）
# ---------------------------------------------------------------

resource "aws_security_group" "db" {
  name        = "household-finances-db"
  description = "RDS: MySQL from the app EC2 only"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description     = "MySQL from EC2"
    from_port       = 3306
    to_port         = 3306
    protocol        = "tcp"
    security_groups = [aws_security_group.app.id]
  }
}

# ---------------------------------------------------------------
# RDS：MySQL 8.4（自宅と同じ番号）、1台だけ（D-9 1-1・3-2）
# ---------------------------------------------------------------

resource "aws_db_instance" "db" {
  identifier     = "household-finances-db"
  engine         = "mysql"
  engine_version = "8.4.13"
  instance_class = "db.t4g.micro"

  allocated_storage = 20
  storage_type      = "gp3"

  username = var.db_username
  password = var.db_password

  vpc_security_group_ids = [aws_security_group.db.id]

  # インターネットからは入れない。EC2 からだけ入れる
  publicly_accessible = false
  multi_az            = false

  # ダミーデータだけなので、自動のバックアップは取らない（D-9 3-5）
  backup_retention_period = 0

  # 消すときに写し（スナップショット）を残さない。残すと料金がかかり続けるため（D-9 3-6）
  skip_final_snapshot = true
  # 確認のあいだだけの環境なので、削除保護は使わない（D-9 3-6）
  deletion_protection = false

  # 設定を変えたら、次の定期メンテナンスを待たずにすぐ反映する
  apply_immediately = true
}
