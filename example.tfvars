# Copy to terraform.tfvars and fill in your app's values:
#   cp example.tfvars terraform.tfvars

region       = "<aws-region>"    # e.g. eu-west-1
project_name = "<your-app-name>" # prefix for every resource name; must be unique in the AWS account

# Networking
vpc_cidr            = "10.2.0.0/16"
public_subnet_cidr  = "10.2.1.0/24"
private_subnet_cidr = "10.2.2.0/24"

# t3.medium = 2 vCPU / 4 GiB; t3.micro is Free Tier eligible
instance_type = "t3.medium"

# Root EBS volume size in GiB (gp3)
root_volume_size = 60

# Your public IP for SSH access (curl -s https://checkip.amazonaws.com)
my_ip = "<your-ip>/32"

# Local public key uploaded as the EC2 key pair
public_key_path = "~/.ssh/id_ed25519.pub"
