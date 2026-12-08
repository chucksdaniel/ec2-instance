# EC2 + ECR Dev Environment

Reusable Terraform for an app's dev environment on AWS. It creates a single Ubuntu 24.04 EC2 instance that can pull Docker images from ECR, in its own VPC.

To provision for a different app, clone this repo, create your own `terraform.tfvars` with that app's `project_name`, region and other values, and deploy. Every resource name is prefixed with `project_name`, so each app gets its own set of resources.

## What gets created

| Resource | File | Notes |
|---|---|---|
| VPC, internet gateway, public and private subnets, public route table | [vpc.tf](vpc.tf) | VPC `10.2.0.0/16`; the private subnet is created but not used yet |
| Security group | [sg.tf](sg.tf) | SSH (22) from `my_ip` only; HTTP (80), HTTPS (443) and app (8000) from anywhere; all outbound |
| SSH key pair | [key.tf](key.tf) | Uploads the local public key at `public_key_path` |
| IAM role and instance profile | [iam.tf](iam.tf) | Read-only ECR access, so the instance pulls images without stored credentials |key_name = "myapp-dev-key"

| EC2 instance (Ubuntu 24.04) | [ec2-ubuntu.tf](ec2-ubuntu.tf) | Latest Canonical AMI, in the public subnet |
| Elastic IP | [eip.tf](eip.tf) | Static public IP attached to the instance |
| ECR repository | [ecr.tf](ecr.tf) | `<project_name>-app`, scans images on push |

[ec2.tf](ec2.tf) is an Amazon Linux 2023 version of the instance. It is commented out. Only one of the two EC2 files can be active at a time, because both define `aws_instance.web`.

## Prerequisites

- Terraform 1.5 or later
- AWS CLI with a profile named `admin` (the commands below pass it with `AWS_PROFILE`)
- An SSH key pair on your machine, by default `~/.ssh/id_ed25519` and `~/.ssh/id_ed25519.pub`

## Configuration

Copy the example file and fill in your app's values. `terraform.tfvars` is git-ignored, so each developer keeps their own:

```bash
cp example.tfvars terraform.tfvars
```

```hcl
region          = "<aws-region>"        # e.g. eu-west-1
project_name    = "<your-app-name>"     # prefix for every resource name
instance_type   = "t3.medium"
my_ip           = "<your-ip>/32"
public_key_path = "~/.ssh/id_ed25519.pub"
```

Use a `project_name` that is unique in the AWS account. IAM role names are account-wide, so two apps with the same name will clash on `apply`.

| Variable | Default | Description |
|---|---|---|
| `region` | `eu-west-1` | AWS region |
| `project_name` | `staff-pilot-app` | Prefix for resource names. Always set this for your app |
| `vpc_cidr` | `10.2.0.0/16` | VPC address range |
| `public_subnet_cidr` | `10.2.1.0/24` | Public subnet |
| `private_subnet_cidr` | `10.2.2.0/24` | Private subnet |
| `instance_type` | `t3.medium` | EC2 size; `t3.micro` is Free Tier eligible |
| `my_ip` | — | CIDR allowed to SSH in. Use your own IP with `/32` |
| `public_key_path` | `~/.ssh/id_ed25519.pub` | Public key uploaded as the EC2 key pair |

Values in `terraform.tfvars` override the defaults in [variables.tf](variables.tf).

To find your current IP:

```bash
curl -s https://checkip.amazonaws.com
```

## Deploy

```bash
terraform init
terraform validate
AWS_PROFILE=admin terraform plan -out=tfplan
AWS_PROFILE=admin terraform apply tfplan
```

Saving the plan with `-out` makes sure `apply` does exactly what you reviewed.

To remove everything:

```bash
AWS_PROFILE=admin terraform destroy
```

## Outputs

| Output | Description |
|---|---|
| `instance_static_ip` | Elastic IP. Use this to connect |
| `instance_public_ip` | IP assigned at launch. It is replaced by the Elastic IP, so don't rely on it |
| `instance_id` | EC2 instance ID |
| `ecr_repository_url` | URL to push and pull images |
| `vpc_id`, `public_subnet_id`, `private_subnet_id` | Network IDs |

Show them again at any time with `terraform output`.

## Connect to the instance

The Ubuntu login user is `ubuntu`:

```bash
ssh -i ~/.ssh/id_ed25519 ubuntu@$(terraform output -raw instance_static_ip)
```

If SSH times out, your IP has probably changed. Update `my_ip` and apply again.

## Pull images from ECR on the instance

The instance's IAM role allows ECR pulls, so it needs no access keys. Docker and the AWS CLI are not installed by this Terraform; install them on the instance first.

```bash
REGION=<aws-region>
ECR_URL=<ecr_repository_url output>

aws ecr get-login-password --region $REGION \
  | docker login --username AWS --password-stdin ${ECR_URL%%/*}
docker pull $ECR_URL:latest
```

## Files not committed

[.gitignore](.gitignore) excludes `.terraform/`, state files, `*.tfvars`, saved plans and private keys. Commit `.terraform.lock.hcl` so everyone uses the same provider versions.
