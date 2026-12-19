variable "aws_region" {
  type    = string
  default = "us-east-1"
}

variable "project_name" {
  type    = string
  default = "devops-project1"
}

variable "instance_type" {
  type    = string
  default = "t3.micro"
}

variable "my_ip_cidr" {
  type        = string
  description = "49.37.178.161/32"
}

variable "public_key_path" {
  type    = string
  default = "~/.ssh/devops-key.pub"
}

variable "open_ssh_for_pipeline" {
  type        = bool
  default     = true
  description = "Allow SSH from anywhere so GitHub Actions can deploy"
}