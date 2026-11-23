# Single EC2 instance running the dast-auth-app container. No Kubernetes,
# no NAT, no load balancer — this is deliberately the cheapest possible way
# to expose one Flask app publicly for a Harness APIST/DAST scan engagement.
# Uses the account's default VPC to avoid standing up fresh networking.

data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

# Pick a subnet in an AZ that supports t3.small (us-east-1e in this account
# does not support some instance families) rather than relying on whichever
# subnet id happens to sort first.
data "aws_subnet" "chosen" {
  for_each = toset(data.aws_subnets.default.ids)
  id       = each.value
}

locals {
  supported_azs   = ["us-east-1a", "us-east-1b", "us-east-1c", "us-east-1d", "us-east-1f"]
  eligible_subnet = [for s in data.aws_subnet.chosen : s.id if contains(local.supported_azs, s.availability_zone)][0]
}

data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }
  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# Terraform-generated SSH key pair so no local key file is required up
# front. Private key is written to Terraform state — treat the state file
# as sensitive (it already is, via the S3 backend).
resource "tls_private_key" "ssh" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

resource "aws_key_pair" "this" {
  key_name   = "${var.name}-key"
  public_key = tls_private_key.ssh.public_key_openssh
}

resource "local_sensitive_file" "private_key" {
  filename        = "${path.module}/${var.name}-key.pem"
  content         = tls_private_key.ssh.private_key_pem
  file_permission = "0600"
}

resource "aws_security_group" "this" {
  name        = "${var.name}-sg"
  description = "DAST auth lab: SSH from one IP, app port public for scanner access."
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description = "SSH (restricted)"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.ssh_allowed_cidr]
  }

  ingress {
    description = "App port (public - Harness-hosted scanners run outside this VPC)"
    from_port   = var.app_port
    to_port     = var.app_port
    protocol    = "tcp"
    cidr_blocks = [var.scanner_allowed_cidr]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_instance" "this" {
  ami                         = data.aws_ami.al2023.id
  instance_type               = var.instance_type
  subnet_id                   = local.eligible_subnet
  vpc_security_group_ids      = [aws_security_group.this.id]
  key_name                    = aws_key_pair.this.key_name
  associate_public_ip_address = true

  user_data = templatefile("${path.module}/user-data.sh.tftpl", {
    app_port = var.app_port
  })

  root_block_device {
    volume_size = 30
    volume_type = "gp3"
  }
}

resource "aws_eip" "this" {
  instance = aws_instance.this.id
  domain   = "vpc"
}

output "public_ip" {
  value       = aws_eip.this.public_ip
  description = "Stable public IP of the DAST auth lab instance."
}

output "base_url" {
  value       = "http://${aws_eip.this.public_ip}:${var.app_port}"
  description = "Base URL for the dast-auth-app API."
}

output "ssh_command" {
  value       = "ssh -i ${var.name}-key.pem ec2-user@${aws_eip.this.public_ip}"
  description = "SSH command using the Terraform-generated key."
}
