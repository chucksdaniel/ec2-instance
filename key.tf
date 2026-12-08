resource "aws_key_pair" "dev" {
  key_name   = "${var.project_name}-dev-key"
  public_key = file(var.public_key_path)

  tags = {
    Name = "${var.project_name}-dev-key"
  }
}