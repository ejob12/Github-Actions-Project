# Ansible: install software on the two EC2 instances

Terraform [creates the two servers](../terraform/README.md). Ansible installs the software on them over SSH.

## What each role installs

| Role | Installs | Applied to |
|---|---|---|
| `common` | `curl`, `wget`, `unzip`, `tar`, `git`, `jq`, Python packages | both hosts |
| `java` | OpenJDK 17 | `runner` |
| `maven` | Apache Maven | `runner` |
| `docker` | Docker Engine + Docker Compose plugin | `runner`, `sonarqube` |
| `awscli` | AWS CLI v2 | `runner` |
| `kubectl` | `kubectl` (latest stable) | `runner` |
| `trivy` | Trivy + Gitleaks (security scanners) | `runner` |
| `github_runner` | GitHub Actions self-hosted runner service | `runner` (only when you pass a token) |
| `sonarqube` | SonarQube + PostgreSQL via Docker Compose, port 9000 | `sonarqube` |

Together these cover everything `.github/workflows/cicd-3.yml` needs on the runner: Java, Maven, Docker, AWS CLI, kubectl, Trivy, Gitleaks, `unzip`, `git`, and the runner agent.

The mapping is in `site.yml`.

## Step 1: Get an inventory

If you ran `terraform apply`, `inventory.ini` was already generated with your real public IPs.
Otherwise copy the example and fill in the IPs yourself:

```powershell
Copy-Item inventory.ini.example inventory.ini
notepad inventory.ini
```

Check that Ansible can reach the servers:

```powershell
cd C:\Users\hp\Projects\Github-Actions-Project\ansible
ansible-inventory --graph
ansible all -m ping
```

## Step 2: Install everything

```powershell
ansible-playbook site.yml
```

That single command installs Java, Maven, Docker, AWS CLI, kubectl, Trivy, Gitleaks, SonarQube, and the basic tools.

### Run only one part

```powershell
ansible-playbook site.yml --tags sonarqube
ansible-playbook site.yml --limit runner --tags maven
```

### Register the GitHub Actions runner automatically

1. In GitHub, open **Settings → Actions → Runners → New self-hosted runner → Linux**, and copy the **registration token** (it expires quickly).
2. In PowerShell (from this folder):

   ```powershell
   $token = Read-Host "Paste the GitHub runner token" -AsSecureString
   $plain = [System.Net.NetworkCredential]::new("", $token).Password
   ansible-playbook site.yml -e "github_repo_url=https://github.com/<YOUR_GITHUB_USER>/<YOUR_REPO>" -e "github_runner_token=$plain" --limit runner
   ```

3. In GitHub, **Settings → Actions → Runners** should now show your runner as **Idle**.

> If you cannot register automatically, follow the manual commands GitHub shows on that page after installing the `common`, `java`, `maven`, `docker`, `awscli`, `kubectl`, and `trivy` roles.

## Step 3: Verify

```powershell
ansible runner -a "mvn -version"
ansible runner -a "docker --version"
ansible runner -a "aws --version"
ansible runner -a "kubectl version --client"
ansible runner -a "trivy --version"
ansible runner -a "gitleaks version"
ansible sonarqube -a "docker compose -f /opt/sonarqube-docker/compose.yml ps" --become
```

Open `http://<SONARQUBE_PUBLIC_IP>:9000`, log in with `admin` / `admin`, change the password, and create an analysis token for `SONAR_TOKEN`.

## Notes for Windows PowerShell

- Ansible runs from your Windows machine and connects to Linux over SSH; you do **not** need to install Ansible on the EC2 instances.
- Use forward slashes in `ansible_ssh_private_key_file` (for example `C:/Users/hp/.ssh/my-ec2-key.pem`).
- Seeing `[WARNING]: Ansible is being run in a world writable directory ... ignoring it as an ansible.cfg source` on Windows? It is harmless, but you can silence it by running `ansible-playbook` with `$env:ANSIBLE_CONFIG = ".\ansible.cfg"` first.
- The playbook is safe to run again (idempotent): software already installed is not reinstalled.
- After Ansible adds the `ubuntu` user to the `docker` group, **reconnect or reboot** the runner so the GitHub Actions runner process picks up the new group membership. Alternatively run `newgrp docker` in an SSH session.
