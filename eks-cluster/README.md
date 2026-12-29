# Terraform: deploy an AWS EKS cluster

This folder creates a real Kubernetes cluster on AWS using **Amazon EKS**:
- a new VPC with 2 public subnets and an internet gateway,
- the EKS control plane (the Kubernetes API server),
- a managed worker node group (EC2 instances where your pods run),
- IAM roles for the cluster and the nodes,
- an optional EKS access entry for the IAM identity used by GitHub Actions.

It is separate from `../terraform` so you can create the EKS cluster only when you need it.

## Step 1: Configure AWS

```powershell
aws configure
terraform output # (after apply)
```

Find your public IP (to restrict the EKS API endpoint):

```powershell
(Invoke-WebRequest -Uri https://checkip.amazonaws.com).Content.Trim()
```

Find the ARN of the IAM user that GitHub Actions will use (optional):

```powershell
aws sts get-caller-identity --query Arn --output text
```

## Step 2: Set your values and create the cluster

> The folder name contains a space, so always put it in quotes in PowerShell.

```powershell
cd C:\Users\hp\Projects\Github-Actions-Project\eks-cluster
Copy-Item terraform.tfvars.example terraform.tfvars
notepad terraform.tfvars

terraform init
terraform plan
terraform apply
```

Type `yes` to confirm. Creating EKS usually takes 10–15 minutes.

## Step 3: Connect kubectl to the new cluster

```powershell
aws eks update-kubeconfig --region ap-south-1 --name bankapp-eks
kubectl get nodes
```

You should see the worker nodes in `Ready` state.

## Step 4: Deploy the bank application

From the repository root:

```powershell
kubectl apply -f ds.yml
kubectl get deployments,services
```

`ds.yml` creates MySQL, the bank app (image `ejob12/bankapp:latest`), and a LoadBalancer service. Wait a minute, then use the LoadBalancer's external address to reach the app.

## Step 5: Give GitHub Actions access to the cluster

1. Copy the raw contents of `$env:USERPROFILE\.kube\config` into a GitHub repository secret named `EKS_KUBECONFIG` (**Settings → Secrets and variables → Actions → New repository secret**). Keep the indentation and line breaks.
2. Add `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY` as secrets for the IAM identity that will run `kubectl`.
3. If that IAM identity is different from the one that ran `terraform apply`, set `deployer_iam_arn` in `terraform.tfvars` and run `terraform apply` so Terraform creates the EKS access entry with admin permissions.
4. In `.github/workflows/cicd-3.yml`, uncomment the `deploy_to_kubernetes` job at the bottom to enable deployment to EKS.

## Clean up (important for cost)

EKS charges for the control plane every hour, plus EC2 worker nodes. Delete everything when you finish:

```powershell
kubectl delete -f ds.yml            # removes the LoadBalancer and app first
cd C:\Users\hp\Projects\Github-Actions-Project\eks-cluster
terraform destroy
```
