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
- A **runner** is the computer that actually executes the steps. It can be a computer rented from GitHub (`ubuntu-latest`) or **your own EC2 server** (`self-hosted`). Right now this project uses GitHub's `ubuntu-latest` so you can test the pipeline immediately; later you will switch it to your own EC2 server.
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
GitHub  ──triggers──►  Ubuntu runner (GitHub-hosted now; your EC2 later)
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

- `terraform/` — creates the EC2 instances.
- `ansible/` — installs Java, Maven, Docker, SonarQube, AWS CLI, kubectl, Trivy, Gitleaks, and the GitHub runner agent on them.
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

Every job in this file currently has `runs-on: ubuntu-latest`. That means **GitHub's free Ubuntu computer** runs the steps, so the workflow works before you build your own runner. Most jobs start with `actions/checkout@v4` — that is how a job gets a copy of your repository onto the runner (the final push job does not need the code).

> **Switching to your own EC2 runner later:** once your remote self-hosted runner is registered in GitHub, replace `ubuntu-latest` with `self-hosted` on every `runs-on:` line in `cicd-3.yml` (10 lines, including the commented deploy job). That one change moves the whole pipeline to your EC2 machine.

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

> **Ready to run:** the leftover Markdown code fences were removed and `runs-on` was changed from `self-hosted` to `ubuntu-latest`, so GitHub Actions can pick up the jobs right away. The only external things still needed for a fully green run are a reachable SonarQube server (`SONAR_TOKEN` + `SONAR_HOST_URL`) and Docker Hub credentials (`DOCKERHUB_USERNAME` + `DOCKERHUB_TOKEN`). Note that `ds.yml` and `application.properties` contain the demo password `Test@123` — if a secret scanner flags it, move the password to GitHub secrets for a real deployment.

> The older files `cicd.yml` and `cicd-2.yml` are earlier practice versions of the same pipeline. `cicd-3.yml` is the one to study.

---

## 4. Before the workflow can run: one-time setup

Do these in order, using **PowerShell** on your Windows machine (you already have AWS CLI, Terraform, and Ansible installed).

### A. Log in to AWS

```powershell
aws configure
```

Enter your AWS Access Key ID, Secret Access Key, region (`eu-north-1`), and output format (`json`).

### B. Create the EC2 servers with Terraform

```powershell
cd C:\Users\hp\Projects\Github-Actions-Project\terraform
Copy-Item terraform.tfvars.example terraform.tfvars
notepad terraform.tfvars        # set key_pair_name, your IP, and .pem path
terraform init
terraform plan
terraform apply
```

This creates the `runner`, `sonarqube`, `maven`, and `docker` EC2 instances and writes their IP addresses into `ansible/inventory.ini`. Full instructions: [terraform/README.md](terraform/README.md).

### C. Install the software with Ansible

```powershell
cd C:\Users\hp\Projects\Github-Actions-Project\ansible
ansible all -m ping
ansible-playbook site.yml
```

Ansible SSHs into each server and installs the right tools: Java + Maven on the runner, Docker + SonarQube on the SonarQube server, and so on. Full instructions: [ansible/README.md](ansible/README.md).

### D. SonarQube first login

1. Open `http://<SONARQUBE_EC2_PUBLIC_IP>:9000`.
2. Log in with `admin` / `admin` and change the password.
3. Create an analysis token (**Administration → Security → Tokens**) and save it — you will put it in `SONAR_TOKEN`.

### E. Add secrets and variables in GitHub

Go to **Settings → Secrets and variables → Actions**. Add **Secrets** under *Secrets* and plain values under *Variables*:

| Type | Name | Value |
|---|---|---|
| Secret | `SONAR_TOKEN` | Your SonarQube analysis token |
| Variable | `SONAR_HOST_URL` | `http://<SONARQUBE_EC2_PUBLIC_IP>:9000` (example in old notes: `http://13.51.107.213:9000`) |
| Secret | `DOCKERHUB_TOKEN` | Docker Hub access token with read/write permission |
| Variable | `DOCKERHUB_USERNAME` | `ejob12` (or your own Docker Hub username — also change the image name in `cicd-3.yml` and `ds.yml`) |
| Secret | `AWS_ACCESS_KEY_ID` | Access key for the IAM identity allowed to use the EKS cluster |
| Secret | `AWS_SECRET_ACCESS_KEY` | Secret key for the same IAM identity |
| Secret | `EKS_KUBECONFIG` | Raw YAML contents of your EKS kubeconfig (only needed if you enable the deploy job) |

**Never** put tokens, access keys, or kubeconfig contents into `.yml` files or commit them to Git. Terraform state and `.tfvars` files are ignored by `.gitignore` for this reason.

> On GitHub's `ubuntu-latest`, Java/Maven are set up by `actions/setup-java@v4`, Docker is already installed, and SonarQube + Docker Hub are reached over the internet. Make sure your SonarQube EC2 security group allows port 9000 from the internet (or from GitHub's runners) and that your `SONAR_HOST_URL`, `SONAR_TOKEN`, `DOCKERHUB_USERNAME`, and `DOCKERHUB_TOKEN` are set. If you do not have SonarQube or Docker Hub yet, comment out the `sonarqube` and `docker_push` jobs (and adjust the `needs:` lines that point to them) until you do.

### F. Run the workflow now (on GitHub's runner)

Push any change to `main`:

```powershell
git add .
git commit -m "My first GitHub Actions change"
git push origin main
```

Then open the **Actions** tab in GitHub, click the latest run, and click each job to read its log. That is the best way to learn!

### G. Later: implement the remote self-hosted runner

Once the GitHub-hosted run is green and you are ready to use your own EC2 machine:

1. In GitHub: **Settings → Actions → Runners → New self-hosted runner → Linux**.
2. Either run the commands GitHub shows on that page inside your `runner` EC2 instance, **or** let Ansible register it using the token (see [ansible/README.md](ansible/README.md)).
3. Keep the runner service running. In **Settings → Actions → Runners**, it should show **Idle**.
4. In `.github/workflows/cicd-3.yml`, replace `runs-on: ubuntu-latest` with `runs-on: self-hosted` (10 places) and push the change. From then on, your EC2 instance runs the pipeline, with Java, Maven, Docker, AWS CLI, kubectl, Trivy, and Gitleaks already installed by Ansible.

---

## 5. Creating the EKS cluster (optional)

If you want to deploy the app to Kubernetes, create the cluster first:

```powershell
cd C:\Users\hp\Projects\Github-Actions-Project\eks-cluster
Copy-Item terraform.tfvars.example terraform.tfvars
notepad terraform.tfvars
terraform init
terraform apply
```

Then connect `kubectl` and deploy the app:

```powershell
aws eks update-kubeconfig --region eu-north-1 --name bankapp-eks
kubectl get nodes
kubectl apply -f ds.yml
```

To let GitHub Actions deploy to that cluster:

1. Run `aws eks update-kubeconfig --region eu-north-1 --name <EKS_CLUSTER_NAME>` on a trusted machine.
2. Copy the **complete raw YAML** of `~/.kube/config` (on Windows: `$env:USERPROFILE\.kube\config`) into the `EKS_KUBECONFIG` secret. Keep its indentation and line breaks; do **not** base64-encode it.
3. Add `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY` for an IAM identity that has EKS admin access (the `deployer_iam_arn` variable in `eks-cluster/terraform.tfvars` grants this automatically).
4. Uncomment the `deploy_to_kubernetes` job at the bottom of `.github/workflows/cicd-3.yml`.

The workflow's AWS region is `eu-north-1`, and the image in `ds.yml` is `ejob12/bankapp:latest` — it must match what the `docker_push` job pushes. Full instructions: [eks-cluster/README.md](eks-cluster/README.md).

---

## 6. Common beginner problems and fixes

| You see... | Usually because... | Fix |
|---|---|---|
| `mvn: command not found` | Maven not installed on the runner | `ansible-playbook site.yml --limit runner --tags maven` |
| `unzip: command not found` | `unzip` missing when installing AWS CLI | `ansible-playbook site.yml --limit runner --tags common` |
| `permission denied while trying to connect to the Docker daemon` | Runner user not in the `docker` group in its current session | Reboot/reconnect the runner, or run `newgrp docker` in an SSH session |
| Workflow never starts | Push was not to `main`, or (in `self-hosted` mode) your runner is offline | Push to `main`; if using `self-hosted`, check **Settings → Actions → Runners** shows **Idle** |
| SonarQube step fails to connect | Wrong `SONAR_HOST_URL`, or port 9000 blocked | With `ubuntu-latest`, open port 9000 to GitHub's runners; with `self-hosted`, allow your runner EC2's IP |
| Quality Gate failed | SonarQube found code issues | Open SonarQube in the browser to see which issues failed the gate |
| `docker push` fails with "denied" | Wrong Docker Hub username/token | Check `DOCKERHUB_USERNAME` and `DOCKERHUB_TOKEN` |
| AWS bill is growing | EC2 / EKS resources still running | Run `terraform destroy` in `terraform/` and in `eks-cluster/` when done |

---

## 7. Where everything lives

| Path | What it is |
|---|---|
| `.github/workflows/cicd-3.yml` | **Main workflow to study** (9 active jobs + 1 commented EKS job) |
| `.github/workflows/cicd.yml`, `cicd-2.yml` | Older practice versions |
| `pom.xml`, `src/` | Java 17 Spring Boot bank app and its tests |
| `Dockerfile` | Builds the Docker image from the `.jar` |
| `ds.yml` | Kubernetes files for MySQL + the bank app |
| `maven-install.sh`, `sonarqube-install.sh` | Older manual installer scripts (Ansible roles now do this automatically) |
| `Setup-RBAC.md` | Notes on Kubernetes service accounts and roles |
| `terraform/` | Creates EC2 instances + writes `ansible/inventory.ini` |
| `ansible/` | Installs software on those instances |
| `eks-cluster/` | Creates an AWS EKS cluster |
