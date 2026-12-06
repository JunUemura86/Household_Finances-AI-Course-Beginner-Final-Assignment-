# terraform apply のあとに表示するもの

output "ec2_public_ip" {
  description = "EC2 の公開用の IP アドレス"
  value       = aws_instance.app.public_ip
}

output "app_url" {
  description = "アプリのアドレス（nip.io：D-9 2-3）"
  value       = "https://${replace(aws_instance.app.public_ip, ".", "-")}.nip.io"
}

output "app_domain" {
  description = "証明書を取るときに使う名前（.env の APP_DOMAIN に書く）"
  value       = "${replace(aws_instance.app.public_ip, ".", "-")}.nip.io"
}

output "ssh_command" {
  description = "EC2 に入るコマンド"
  value       = "ssh -i ~/.ssh/household_finances_ed25519 ec2-user@${aws_instance.app.public_ip}"
}

output "db_host" {
  description = "RDS の場所（.env の DB_HOST に書く）"
  value       = aws_db_instance.db.address
}
