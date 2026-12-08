resource "aws_eip" "web" {
  domain = "vpc"
}
resource "aws_eip_association" "web" {
  instance_id   = aws_instance.web.id
  allocation_id = aws_eip.web.id
}