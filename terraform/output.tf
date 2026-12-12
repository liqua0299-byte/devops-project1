output "public_ip" {
  value = aws_instance.web.public_ip
}

output "ecr_repository_url" {
  value = aws_ecr_repository.app.repository_url
}