# Terraform: create the EC2 instances

This folder creates the virtual machines (EC2 instances) that GitHub Actions will use.
It does **not** install software — [Ansible](../ansible/README.md) does that.

By default it creates four Ubuntu 22.04 instances:

| Name | Role (Ansible group) | Default size | What it is for |
|---|---|---|---|
| `runner` | `runner` | `m7i-flex.large` | GitHub Actions self-hosted runner (Java, Maven, Docker, AWS CLI, kubectl, Trivy) |
| `sonarqube` | `sonarqube` | `m7i-flex.large` | SonarQube code-quality server (port 9000) |
| `maven` | `maven` | `m7i-flex.large` | A machine with Java + Maven |
| `docker` | `docker` | `m7i-flex.large` | A machine with Docker |

You can add, remove, or resize instances in `terraform.tfvars`.

## One-time setup (Windows PowerShell)

1. Configure AWS credentials so Terraform and the AWS CLI can talk to your account:

   ```powershell
   aws configure
   ```

   Enter your **AWS Access Key ID**, **Secret Access Key**, default region (`eu-north-1`), and output format (`json`).

2. Create an EC2 key pair (so you can SSH into the instances). Keep the `.pem` file safe and never commit it:

   ```powershell
   New-Item -ItemType Directory -Force "$env:USERPROFILE\.ssh" | Out-Null
   aws ec2 create-key-pair --key-name my-ec2-key --query 'KeyMaterial' --output text | Set-Content -NoNewline "$env:USERPROFILE\.ssh\my-ec2-key.pem"
   ```

   If you already have a key pair in AWS, just use its name in step 4.

3. Find your current public IP so only your PC can SSH in:

   ```powershell
   (Invoke-WebRequest -Uri https://checkip.amazonaws.com).Content.Trim()
   ```

4. Create your own variables file:

   ```powershell
   Copy-Item terraform.tfvars.example terraform.tfvars
   notepad terraform.tfvars
   ```

   Set `key_pair_name`, `allowed_ssh_cidrs` (your IP + `/32`), and `ansible_private_key_path`.

5. Create the instances:

   ```powershell
   terraform init
   terraform plan
   terraform apply
   ```

   Type `yes` when asked to confirm.

6. Terraform automatically writes `../ansible/inventory.ini` with the new public IPs and SSH settings. That file is ignored by Git.

## Useful commands

```powershell
terraform show                     # See what was created
terraform output                   # Print public IPs and SSH example
terraform apply -var='instances={}' # (example of overriding a variable)
terraform destroy                  # DELETE all instances when you are done
```

> **Cost reminder:** EC2 instances are billed while they run. Run `terraform destroy` when you finish studying.

## How to change the instance list

Edit `terraform.tfvars`, for example:

```hcl
instances = {
  runner = {
    role          = "runner"
    instance_type = "m7i-flex.large"
    volume_size   = 30
    ports         = []
  }
  sonarqube = {
    role          = "sonarqube"
    instance_type = "m7i-flex.large"
    volume_size   = 30
    ports         = [9000]
  }
}
```

`role` must match a group in `ansible/site.yml` (`runner`, `maven`, `docker`, `sonarqube`) so Ansible knows which software to install. `ports` are extra TCP ports to open in the security group; SSH port 22 is always opened to `allowed_ssh_cidrs`.

Next step: [run the Ansible playbooks](../ansible/README.md).
