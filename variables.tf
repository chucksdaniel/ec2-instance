variable "region" {
  default = "eu-west-1"
}

variable "project_name" {
  default = "staff-pilot-app"
}

variable "vpc_cidr" {
  default = "10.2.0.0/16"
}

variable "public_subnet_cidr" {
  default = "10.2.1.0/24"
}

variable "private_subnet_cidr" {
  default = "10.2.2.0/24"
}

variable "instance_type" {
  default = "t3.medium"
}

variable "root_volume_size" {
  description = "Root EBS volume size in GiB"
  type        = number
  default     = 60
}

# variable "key_name" {
#   description = "Existing EC2 key pair name for SSH access"
#   type        = string
# }

variable "my_ip" {
  description = "Your IP in CIDR notation, e.g. 203.0.113.5/32"
  type        = string
  default = "105.112.176.171/32"
}

variable "public_key_path" {
  description = "Path to your local public SSH key"
  default     = "~/.ssh/id_ed25519.pub"
}
