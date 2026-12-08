# data "aws_ami" "amazon_linux" {
#   most_recent = true
#   owners      = ["amazon"]
# 
#   filter {
#     name   = "name"
#     # values = ["amzn2-ami-kernel-*-x86_64-gp2"]
#     values = ["al2023-ami-*-x86_64"]
#   }
# 
#   filter {
#     name   = "architecture"
#     values = ["x86_64"]
#   }
# 
#   filter {
#     name   = "virtualization-type"
#     values = ["hvm"]
#   }
# }
# 
# resource "aws_instance" "web" {
#   ami                    = data.aws_ami.amazon_linux.id
#   instance_type          = var.instance_type
#   subnet_id              = aws_subnet.public.id
#   vpc_security_group_ids = [aws_security_group.web.id]
#   # key_name               = var.key_name
#   key_name               = aws_key_pair.dev.key_name   # changed from var.key_name if you want to cpy from local
# 
#   iam_instance_profile   = aws_iam_instance_profile.ec2_ecr.name   # added for the ec2 to be able to pull from ecr
# 
# 
#   tags = {
#     Name = "${var.project_name}-dev-web"
#   }
# }