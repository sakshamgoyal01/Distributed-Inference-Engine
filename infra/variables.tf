variable "aws_region" {
  default = "ap-south-1"
}

variable "key_name" {
  description = "Name of your AWS EC2 key pair"
  type        = string
}

variable "your_ip" {
  description = "Your local machine IP for SSH access (x.x.x.x/32)"
  type        = string
}
