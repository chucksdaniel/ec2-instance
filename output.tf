output "vpc_id" {
  value = aws_vpc.dev.id
}

output "public_subnet_id" {
  value = aws_subnet.public.id
}

output "private_subnet_id" {
  value = aws_subnet.private.id
}

output "instance_id" {
  value = aws_instance.web.id
}

output "instance_public_ip" {
  value = aws_instance.web.public_ip
}

output "instance_static_ip" {
  value = aws_eip.web.public_ip
}

output "ecr_repository_url" {
  value = aws_ecr_repository.app.repository_url
}