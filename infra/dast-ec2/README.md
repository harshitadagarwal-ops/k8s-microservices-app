# infra/dast-ec2

Single EC2 instance for the `dast-auth-app` DAST scan target (OAuth2,
Bearer, JWT, API Key, Basic Auth mechanisms + OWASP-style vulnerabilities —
see `../../dast-auth-app/README.md`). Chosen over EKS for this engagement
to cut cost: no control plane fee, no NAT gateway, no node group — just one
small on-demand instance running a single Docker container.

## What this creates

- One EC2 instance (`t3.small` by default) in the account's **default VPC**
  (no new networking stood up)
- A security group: SSH restricted to `var.ssh_allowed_cidr` (your IP —
  required, no default), app port open to `var.scanner_allowed_cidr`
  (defaults to `0.0.0.0/0` since Harness-hosted scanners run outside this
  VPC and don't publish a fixed IP range to allowlist)
- A Terraform-generated SSH key pair (private key written locally to
  `dast-auth-lab-key.pem`, gitignored — never commit it)
- An Elastic IP so the address is stable across stop/start

No IAM roles are created for the instance (the app makes no AWS API calls),
which also sidesteps the `iam:TagRole`/`iam:TagPolicy` guardrail issue seen
in `infra/eks`.

## Deploy

**1. MFA session** (same Avyka account guardrail as `infra/eks`):

```powershell
aws sts get-session-token --serial-number arn:aws:iam::105673693246:mfa/<device> --token-code <6-digit>
# export AccessKeyId/SecretAccessKey/SessionToken into profile "avyka-mfa"
$env:AWS_PROFILE = "avyka-mfa"
```

**2. Apply** (replace with your own IP — never leave this as `0.0.0.0/0`):

```powershell
terraform init
terraform apply -var="ssh_allowed_cidr=<your-ip>/32"
```

**3. Push the app and start it** (from WSL/bash, needs `ssh`/`scp`):

```bash
./deploy.sh
```

This copies `../../dast-auth-app/*` to the instance, builds the Docker
image there, and runs it with `--restart unless-stopped` so it survives
reboots.

**4. Verify:**

```bash
curl http://$(terraform output -raw public_ip):8080/health
```

## Cost

`t3.small` on-demand is roughly $0.021/hr (~$0.50/day) in `us-east-1`, plus
negligible EBS/EIP cost. No NAT, no ALB, no control plane fee — an order of
magnitude cheaper than the EKS setup for a single-app scan target.

## Teardown

```powershell
terraform destroy -var="ssh_allowed_cidr=<your-ip>/32"
```

This is a single, non-HA instance with ephemeral SQLite data (recreated on
every container start) — destroying it loses nothing that matters.
