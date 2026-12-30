# Learn GitHub Actions with a Real Project

This repository is a **practice project** for learning GitHub Actions, AWS, Terraform, and Ansible.

The application inside is a small Java (Spring Boot) bank app. Every time you push code to `main`, GitHub Actions automatically checks it, tests it, scans it for security problems, builds a Docker image, and uploads that image to Docker Hub. There is also an optional last step that deploys the app to AWS EKS (Kubernetes).

You do **not** need to know all of this on day one. Start with the first two sections.

---

## 1. What is GitHub Actions? (the 2-minute explanation)

Think of GitHub Actions as a **robot helper that lives in GitHub**.

You give it a **recipe** written in a YAML file. When something happens in your repository (for example, you push new code), the robot wakes up and follows the recipe line by line: download the code, compile it, run tests, build a Docker image, and so on.

- The recipe file is called a **workflow**. Workflows live in `.github/workflows/`.
- The event that wakes the robot up is called a **trigger** (for example: "on push to `main`").
- One big chunk of work is called a **job** (for example: "run tests").
- Each small command inside a job is called a **step** (for example: "install Java", then "run `mvn test`").
- A **runner** is the computer that actually executes the steps. It can be a computer rented from GitHub (`ubuntu-latest`) or **your own EC2 server** (`self-hosted`). This project uses **your own EC2 server** (`self-hosted`), created by Terraform and set up by Ansible.
- An **action** is a ready-made step someone else wrote, so you do not have to write all the commands yourself. For example, `actions/checkout@v4` downloads your repository code.

### Tiny example of a workflow file

```yaml
name: My First Workflow          # name shown in GitHub's Actions tab

on:                              # WHEN to run (the trigger)
  push:
    branches: [main]             # when someone pushes to main

jobs:                            # WHAT to do
  say_hello:                     # name of job 1
    runs-on: ubuntu-latest       # which computer runs it
    steps:                       # the checklist
      - name: Get the code
        uses: actions/checkout@v4   # "uses" = run a ready-made action
      - name: Print a message
        run: echo "Hello!"          # "run" = run a shell command
```

Two more words you will see:

- `needs: some_job` means "wait until `some_job` finishes successfully before starting this job".
- `${{ secrets.NAME }}` and `${{ vars.NAME }}` are placeholders. GitHub replaces them at run time with a **secret** (hidden password/token) or a **variable** (plain text value) that you saved in **Settings → Secrets and variables → Actions**. Never write real passwords directly in a workflow file.

---

## 2. The big picture of this project

Here is the whole story in one line:

> **You push code → GitHub Actions downloads it → compiles & tests it → scans it → checks code quality in SonarQube → builds a Docker image → pushes the image to Docker Hub → (optional) deploys to EKS.**

```
Your PC (PowerShell)
   │  git push
   ▼
GitHub  ──triggers──►  Self-hosted runner (your Ubuntu EC2 instance)
                          │
                          ├─ compile Java code
                          ├─ scan files for secrets (Trivy, Gitleaks)
                          ├─ run unit tests
                          ├─ package a .jar file
                          ├─ send code to SonarQube (another EC2 instance)
                          ├─ build Docker image using the .jar
                          ├─ scan the Docker image
                          └─ push image to Docker Hub
                                   │
                                   └─ (optional job, currently off) deploy to AWS EKS
```

To create those EC2 servers and install their software, this repo also includes:

- `terraform/` — creates **two** EC2 instances (`m7i-flex.large`, `eu-north-1`): the runner and the SonarQube server, and prints their public IPs and SSH login commands.
- `ansible/` — installs Java, Maven, Docker, AWS CLI, kubectl, Trivy, Gitleaks, and the GitHub runner agent on the runner; Docker and SonarQube on the second instance.
- `eks-cluster/` — creates an AWS EKS Kubernetes cluster.

---

## 3. Step-by-step: read `cicd-3.yml` like a beginner

`cicd-3.yml` is the **current workflow**. Open it side by side with this section while reading.

At the very top:

```yaml
name: CI/CD Pipeline(05)
on:
  push:
    branches:
      - main
jobs:
```

Translation: *"This workflow is called CI/CD Pipeline(05). Run it every time code is pushed to the `main` branch."*

Every job in this file has `runs-on: self-hosted`. That means **your EC2 runner** executes the commands, not GitHub's servers. Most jobs start with `actions/checkout@v4` — that is how a job gets a copy of your repository onto the runner (the final push job does not need the code).

> **Before a run starts:** your self-hosted runner must be installed, online, and showing **Idle** in **Settings → Actions → Runners**. If it is offline, jobs wait forever. Setup steps are in section 4 below.

Now the 9 active jobs, in order. Each one waits for the previous one using `needs:`.

### Step 1 — `compile`: Compile Application

- **What it does:** Downloads the code (`actions/checkout@v4`), installs Java 17 (`actions/setup-java@v4`), and runs `mvn clean compile`.
- **Why:** `compile` turns the human-readable `.java` files into bytecode the computer can run. It is the fastest way to catch a typing mistake.
- **Beginner note:** Maven is the build tool for Java projects in this repo (`pom.xml` is its instruction manual). `cache: maven` remembers downloaded libraries so the next run is faster.

### Step 2 — `trivy_fs_scan`: Trivy Filesystem Scan

- **Needs:** `compile`.
- **What it does:** Uses `aquasecurity/trivy-action@master` to look through your files for **accidentally committed secrets** (like API keys) and **misconfigurations** (unsafe settings).
- **Why:** Passwords in Git are a common way accounts get hacked.
- **Extra:** It writes `trivy-fs-report.txt` and uploads it with `actions/upload-artifact@v4`. An **artifact** is just a file saved by the workflow so you can download it from the run's summary page.

### Step 3 — `gitleaks_scan`: Gitleaks Secret Scan

- **Needs:** `trivy_fs_scan`.
- **What it does:** Runs a second secret scanner, `gitleaks/gitleaks-action@v2`, which checks the Git history too.
- **Why:** Two scanners are better than one. If either finds a real secret, the workflow stops.

### Step 4 — `test`: Maven Unit Tests

- **Needs:** `gitleaks_scan`.
- **What it does:** Sets up Java 17 again and runs `mvn test`.
- **Why:** The project has automatic tests in `src/test/`. This checks that the app's logic still works after your change. If a test fails, later steps do not run.

### Step 5 — `package`: Package Application

- **Needs:** `test`.
- **What it does:** Runs `mvn clean package` to build the finished `.jar` file (a packaged Java app) and uploads it as an artifact named `app-jar`.
- **Why:** That `.jar` is what will go inside the Docker image in Step 7.

### Step 6 — `sonarqube`: SonarQube Analysis

- **Needs:** `package`.
- **What it does:**
  1. Checks out the code with `fetch-depth: 0` (full Git history, which SonarQube needs for accurate reporting).
  2. Runs `SonarSource/sonarqube-scan-action@v5` using `SONAR_TOKEN` (secret) and `SONAR_HOST_URL` (variable) to send the code to your SonarQube server.
  3. Runs `sonarsource/sonarqube-quality-gate-action@master`. The **Quality Gate** is SonarQube's pass/fail result. If the code has too many bugs or smells, the workflow fails here.
- **Why:** SonarQube is like a strict code reviewer that never gets tired.

### Step 7 — `docker_build`: Build Docker Image

- **Needs:** `sonarqube`.
- **What it does:** Downloads the `app-jar` artifact into an `app/` folder (`actions/download-artifact@v4`) and runs `docker build -t ejob12/bankapp:latest .`.
- **Why:** Docker packs the `.jar` and Java runtime into one portable "box" (an image) that can run anywhere. Look at `Dockerfile`: it copies `app/*.jar` into the image and starts it with `java -jar app.jar`.
- **Beginner note:** `ejob12/bankapp:latest` is the image name: `<Docker Hub username>/<image name>:<tag>`.

### Step 8 — `trivy_image_scan`: Trivy Docker Image Scan

- **Needs:** `docker_build`.
- **What it does:** Scans the newly built Docker image for known vulnerabilities in its operating system and packages, and uploads `trivy-image-report.txt`.
- **Why:** An image with old, insecure packages should not be published.

### Step 9 — `docker_push`: Push Image to Docker Hub

- **Needs:** `trivy_image_scan`.
- **What it does:** Logs in to Docker Hub using `DOCKERHUB_USERNAME` (variable) and `DOCKERHUB_TOKEN` (secret), then runs `docker push ejob12/bankapp:latest`.
- **Why:** Now the image is stored online and Kubernetes (or anyone else) can download it.

### Step 10 — `deploy_to_kubernetes`: Deploy to Amazon EKS (currently commented out)

At the bottom of `cicd-3.yml` there is a **disabled** job (every line starts with `#`). `#` means "comment" — GitHub ignores it.

When uncommented, it would: install the AWS CLI, configure AWS credentials, install `kubectl`, write your `EKS_KUBECONFIG` secret to `~/.kube/config`, and run `kubectl apply -f ds.yml` to deploy MySQL + the bank app to your EKS cluster. See the EKS section below before turning it on.

> **Ready for your self-hosted runner:** the workflow uses `runs-on: self-hosted`, and Ansible installs every tool these jobs need on your runner. The only external things still needed for a fully green run are a reachable SonarQube server (`SONAR_TOKEN` + `SONAR_HOST_URL`) and Docker Hub credentials (`DOCKERHUB_USERNAME` + `DOCKERHUB_TOKEN`). Note that `ds.yml` and `application.properties` contain the demo password `Test@123` — if a secret scanner flags it, move the password to GitHub secrets for a real deployment.

> The older files `cicd.yml` and `cicd-2.yml` are fully commented out (disabled). `cicd-3.yml` is the active workflow to study.

---

## 4. Step-by-step: full setup and first run (steps 1 to 8)

Do these **in order**, using **PowerShell** on your Windows machine (AWS CLI, Terraform, and Ansible are already installed).

**Steps 1–7 are enough to run all 9 active jobs of `cicd-3.yml` successfully.** Step 8 is for deploying the app to EKS afterwards.

### Step 1 — AWS login, SSH key pair, and Terraform variables

1. Configure AWS credentials for region `eu-north-1`:

   ```powershell
   aws configure
   ```

   Enter your **AWS Access Key ID**, **Secret Access Key**, region `eu-north-1`, and output format `json`.

2. Create an EC2 key pair in `eu-north-1` (skip if you already have one):

   ```powershell
   New-Item -ItemType Directory -Force "$env:USERPROFILE\.ssh" | Out-Null
   aws ec2 create-key-pair --region eu-north-1 --key-name my-ec2-key --query 'KeyMaterial' --output text | Set-Content -NoNewline "$env:USERPROFILE\.ssh\my-ec2-key.pem"
   ```

3. Find your public IP and create your Terraform variables file:

   ```powershell
   (Invoke-WebRequest -Uri https://checkip.amazonaws.com).Content.Trim()
   cd C:\Users\hp\Projects\Github-Actions-Project\terraform
   Copy-Item terraform.tfvars.example terraform.tfvars
   notepad terraform.tfvars
   ```

   In `terraform.tfvars`, set `key_pair_name` to your key pair name, `allowed_ssh_cidrs` to `<YOUR_IP>/32`, and `ansible_private_key_path` to the `.pem` path. For the learning exercise set `allowed_app_cidrs = ["0.0.0.0/0"]` so the runner can reach SonarQube on port 9000.

### Step 2 — Create the two EC2 instances with Terraform

```powershell
cd C:\Users\hp\Projects\Github-Actions-Project\terraform
terraform init
terraform plan
terraform apply
```

This creates **two** `m7i-flex.large` Ubuntu instances in `eu-north-1`: `runner` and `sonarqube`. At the end of `apply`, Terraform prints their **SSH login commands**, and also writes their IPs into `ansible/inventory.ini`.

Commands to print the public IPs and SSH login at any time (from the `terraform` folder):

```powershell
terraform output                      # All outputs: public IPs + SSH login commands
terraform output instance_public_ips  # Public IPs of both instances
terraform output runner_public_ip     # Public IP of the self-hosted runner
terraform output sonarqube_public_ip  # Public IP of the SonarQube server
terraform output ssh_login_commands   # Ready-to-copy SSH commands for both servers
terraform output sonarqube_url        # http://<sonarqube-public-ip>:9000
```

Full instructions: [terraform/README.md](terraform/README.md).

### Step 3 — Install the software with Ansible (do NOT skip this)

Terraform creates **empty** servers; Ansible installs everything the workflow needs:

```powershell
cd C:\Users\hp\Projects\Github-Actions-Project\ansible
ansible all -m ping
ansible-playbook site.yml
```

- **On `runner`:** Java 17, Maven, Docker + Compose, AWS CLI v2, kubectl, Trivy, Gitleaks, basic tools (`unzip`, `git`, `curl`, `jq`), and (with a token) the GitHub Actions runner agent.
- **On `sonarqube`:** Docker + Compose, then SonarQube with PostgreSQL on port 9000.

Full instructions: [ansible/README.md](ansible/README.md).

### Step 4 — Register the self-hosted runner in GitHub

1. In GitHub: **Settings → Actions → Runners → New self-hosted runner → Linux**.
2. Either run the commands GitHub shows on that page inside your `runner` EC2 instance (SSH in using `terraform output ssh_login_commands`), **or** let Ansible register it using the registration token (it expires quickly):

   ```powershell
   cd C:\Users\hp\Projects\Github-Actions-Project\ansible
   $token = Read-Host "Paste the GitHub runner token" -AsSecureString
   $plain = [System.Net.NetworkCredential]::new("", $token).Password
   ansible-playbook site.yml -e "github_repo_url=https://github.com/ejob12/Github-Actions-Project" -e "github_runner_token=$plain" --limit runner
   ```

3. Keep the runner service running. In **Settings → Actions → Runners**, it must show **Idle** before any job can start.

### Step 5 — SonarQube first login and token

1. Open `http://<SONARQUBE_PUBLIC_IP>:9000` (get the IP from `terraform output sonarqube_url`).
2. Log in with `admin` / `admin` and change the password.
3. Create an analysis token (**Administration → Security → Tokens**) and save it — you will put it in `SONAR_TOKEN`.

### Step 6 — Configure GitHub secrets and variables

Go to **Settings → Secrets and variables → Actions**. Add **Secrets** under *Secrets* and plain values under *Variables*:

| Type | Name | Needed for | Value |
|---|---|---|---|
| Secret | `SONAR_TOKEN` | Steps 1–7 | Your SonarQube analysis token |
| Variable | `SONAR_HOST_URL` | Steps 1–7 | `http://<SONARQUBE_PUBLIC_IP>:9000` |
| Secret | `DOCKERHUB_TOKEN` | Steps 1–7 | Docker Hub access token with read/write permission |
| Variable | `DOCKERHUB_USERNAME` | Steps 1–7 | `ejob12` (or your Docker Hub username — also change the image name in `cicd-3.yml` and `ds.yml`) |
| Secret | `AWS_ACCESS_KEY_ID` | Step 8 only | Access key for an IAM identity allowed to use the EKS cluster |
| Secret | `AWS_SECRET_ACCESS_KEY` | Step 8 only | Secret key for the same IAM identity |
| Secret | `EKS_KUBECONFIG` | Step 8 only | Raw YAML contents of your EKS kubeconfig |

`GITHUB_TOKEN` is provided automatically by GitHub (needed by the Gitleaks step). **Never** put tokens, access keys, or kubeconfig contents into `.yml` files or commit them to Git. Terraform state and `.tfvars` files are ignored by `.gitignore`.

### Step 7 — Trigger and watch the workflow

Push any change to `main`:

```powershell
git add .
git commit -m "My first GitHub Actions change"
git push origin main
```

Open the **Actions** tab in GitHub, click the latest run, and click each of the 9 jobs to read its log. That is the best way to learn!

---

### Step 8 — Deploy the app to Amazon EKS (optional, after steps 1–7 work)

The 9 active jobs stop after pushing the Docker image to Docker Hub. To deploy to Kubernetes as a 10th job:

1. Create the EKS cluster (`m7i-flex.large` worker nodes, `eu-north-1`):

   ```powershell
   cd C:\Users\hp\Projects\Github-Actions-Project\eks-cluster
   Copy-Item terraform.tfvars.example terraform.tfvars
   notepad terraform.tfvars
   terraform init
   terraform apply
   ```

2. Connect `kubectl` and try deploying the app manually first:

   ```powershell
   aws eks update-kubeconfig --region eu-north-1 --name bankapp-eks
   kubectl get nodes
   kubectl apply -f ds.yml
   kubectl get deployments,services
   ```

3. Copy the **complete raw YAML** of `$env:USERPROFILE\.kube\config` into the `EKS_KUBECONFIG` secret. Keep its indentation and line breaks; do **not** base64-encode it.
4. Make sure `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY` belong to an IAM identity with EKS admin access (the `deployer_iam_arn` variable in `eks-cluster/terraform.tfvars` grants this automatically).
5. Uncomment the `deploy_to_kubernetes` job at the bottom of `.github/workflows/cicd-3.yml` and push the file. The workflow will then run `kubectl apply -f ds.yml` after `docker_push`.

The workflow's AWS region is `eu-north-1`, and the image in `ds.yml` is `ejob12/bankapp:latest` — it must match what the `docker_push` job pushes. Full instructions: [eks-cluster/README.md](eks-cluster/README.md).

---

> **Three gotchas to remember:**
> 1. **Port 9000:** `allowed_app_cidrs` in `terraform.tfvars` must allow the runner to reach SonarQube on port 9000 (use `0.0.0.0/0` while learning, or add the runner's public IP and re-run `terraform apply`). Keep SSH port 22 restricted to your IP.
> 2. **Docker group:** run Ansible (step 3) **before** starting the runner service (step 4). If you see "permission denied while connecting to the Docker daemon", reboot the runner EC2.
> 3. **Demo password:** `ds.yml` and `application.properties` contain `Test@123`. If Trivy or Gitleaks flags it, move the password to GitHub secrets for a real deployment.

---

## 5. Common beginner problems and fixes

| You see... | Usually because... | Fix |
|---|---|---|
| `mvn: command not found` | Maven not installed on the runner | `ansible-playbook site.yml --limit runner --tags maven` |
| `unzip: command not found` | `unzip` missing when installing AWS CLI | `ansible-playbook site.yml --limit runner --tags common` |
| `permission denied while trying to connect to the Docker daemon` | Runner user not in the `docker` group in its current session | Reboot/reconnect the runner, or run `newgrp docker` in an SSH session |
| Workflow never starts | Push was not to `main`, or (in `self-hosted` mode) your runner is offline | Push to `main`; if using `self-hosted`, check **Settings → Actions → Runners** shows **Idle** |
| SonarQube step fails to connect | Wrong `SONAR_HOST_URL`, or port 9000 blocked | Open port 9000 on the SonarQube EC2 security group to the runner's IP |
| Quality Gate failed | SonarQube found code issues | Open SonarQube in the browser to see which issues failed the gate |
| `docker push` fails with "denied" | Wrong Docker Hub username/token | Check `DOCKERHUB_USERNAME` and `DOCKERHUB_TOKEN` |
| AWS bill is growing | EC2 / EKS resources still running | Run `terraform destroy` in `terraform/` and in `eks-cluster/` when done |

---

## 6. Where everything lives

| Path | What it is |
|---|---|
| `.github/workflows/cicd-3.yml` | **Main workflow to study** (9 active jobs + 1 commented EKS job) |
| `.github/workflows/cicd.yml`, `cicd-2.yml` | Older practice versions (fully commented out / disabled) |
| `pom.xml`, `src/` | Java 17 Spring Boot bank app and its tests |
| `Dockerfile` | Builds the Docker image from the `.jar` |
| `ds.yml` | Kubernetes files for MySQL + the bank app |
| `maven-install.sh`, `sonarqube-install.sh` | Older manual installer scripts (Ansible roles now do this automatically) |
| `Setup-RBAC.md` | Notes on Kubernetes service accounts and roles |
| `terraform/` | Creates the 2 EC2 instances (`m7i-flex.large`, `eu-north-1`), writes `ansible/inventory.ini`, outputs public IPs and SSH login |
| `ansible/` | Installs software on those instances |
| `eks-cluster/` | Creates an AWS EKS cluster |
