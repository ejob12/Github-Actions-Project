# Terraform: create the two EC2 instances

This folder creates **two** Ubuntu 22.04 EC2 instances (`m7i-flex.large`, `eu-north-1`) that GitHub Actions will use.
It does **not** install software — [Ansible](../ansible/README.md) does that.

| Name | Role (Ansible group) | Size | What it is for |
|---|---|---|---|
| `runner` | `runner` | `m7i-flex.large` | GitHub Actions self-hosted runner (Java, Maven, Docker, AWS CLI, kubectl, Trivy, Gitleaks, runner agent) |
| `sonarqube` | `sonarqube` | `m7i-flex.large` | SonarQube code-quality server (port 9000, runs via Docker Compose) |

## One-time setup (Windows PowerShell)

1. Configure AWS credentials so Terraform and the AWS CLI can talk to your account:

   ```powershell
   aws configure
   ```

   Enter your **AWS Access Key ID**, **Secret Access Key**, default region (`eu-north-1`), and output format (`json`).

2. Create an EC2 key pair (so you can SSH into the instances). Keep the `.pem` file safe and never commit it:

   ```powershell
   New-Item -ItemType Directory -Force "$env:USERPROFILE\.ssh" | Out-Null
   aws ec2 create-key-pair --region eu-north-1 --key-name my-ec2-key --query 'KeyMaterial' --output text | Set-Content -NoNewline "$env:USERPROFILE\.ssh\my-ec2-key.pem"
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

5. Create the two instances:

   ```powershell
   terraform init
   terraform plan
   terraform apply
   ```

   Type `yes` when asked to confirm. When `apply` finishes, Terraform prints the **SSH login commands** for both servers (`ssh_login_commands`) along with the public IPs.

6. Terraform automatically writes `../ansible/inventory.ini` with the new public IPs and SSH settings. That file is ignored by Git.

## Commands to print the public IPs and SSH login

Run these from this `terraform` folder at any time:

```powershell
terraform output                         # Show all outputs (IPs + SSH login commands)
terraform output instance_public_ips     # Public IPs of both instances as a map
terraform output runner_public_ip        # Public IP of the self-hosted runner
terraform output sonarqube_public_ip     # Public IP of the SonarQube server
terraform output ssh_login_commands      # Copy-paste SSH commands for both servers
terraform output sonarqube_url           # http://<public-ip>:9000
```

Example SSH login with the printed command:

```powershell
ssh -i C:/Users/hp/.ssh/my-ec2-key.pem ubuntu@<RUNNER_PUBLIC_IP>
```

## Clean up

```powershell
terraform show                     # See what was created
terraform destroy                  # DELETE both instances when you are done
```

> **Cost reminder:** EC2 instances are billed while they run. Run `terraform destroy` when you finish studying.

## How the two instances are defined

`main.tf` uses `for_each = var.instances`, so the instance list comes from `variables.tf` (or your `terraform.tfvars`):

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

`role` matches the Ansible group in `ansible/site.yml`. `ports` are extra TCP ports opened in the security group; SSH port 22 is always opened to `allowed_ssh_cidrs`.

Next step: [run the Ansible playbooks](../ansible/README.md).
