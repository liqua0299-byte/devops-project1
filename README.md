# DevOps Project 1: End-to-End CI/CD on AWS

A containerized Flask app that is tested, security-scanned, built, and deployed to AWS automatically on every `git push`. The infrastructure is defined in Terraform, the server is configured with Ansible, and a failed deploy rolls back by itself.

> Built as a hands-on project to practise Linux, Git, Docker, Terraform, Ansible, AWS, and CI/CD together.

## What it does

1. A developer pushes code to `main`.
2. GitHub Actions runs the unit tests.
3. The Docker image is built and scanned with Trivy. Serious vulnerabilities stop the pipeline.
4. The image is pushed to Amazon ECR, tagged with the Git commit ID.
5. The pipeline connects to the EC2 server over SSH, pulls the new image, and restarts the container.
6. A health check confirms the app is up. If it fails, the previous version is restored automatically.

## Architecture

### Delivery pipeline

```mermaid
flowchart LR
    Dev([Developer]) -->|git push| Repo[GitHub repository]
    Repo --> Actions

    subgraph Actions["GitHub Actions pipeline"]
        direction LR
        Test[1. Unit tests] --> Build[2. Build Docker image]
        Build --> Scan[3. Trivy scan]
        Scan --> Push[4. Push image]
        Push --> Deploy[5. Deploy over SSH]
    end

    Push -->|image tagged with commit ID| ECR[(Amazon ECR)]
    Deploy -->|runs scripts/deploy.sh| EC2[EC2 server]
    EC2 -->|pull image| ECR
    EC2 -->|health check fails| Rollback[Restore previous image]
```

### AWS infrastructure

```mermaid
flowchart TB
    User([User browser]) -->|HTTP 80| EIP[Elastic IP]

    subgraph AWS["AWS, us-east-1"]
        ECR[(ECR repository: flask-app)]
        IAM[IAM role: ECR read-only]

        subgraph VPC["VPC 10.0.0.0/16"]
            IGW[Internet gateway]
            SG{{Security group: ports 22 and 80}}

            subgraph Subnet["Public subnet 10.0.1.0/24"]
                EC2["EC2 Ubuntu 24.04 with Docker and AWS CLI<br/>Container: flask-app, gunicorn on port 5000"]
            end
        end
    end

    EIP --> IGW --> EC2
    SG -.- EC2
    IAM -.->|attached to| EC2
    EC2 -->|pull image| ECR
```

## Tech stack

| Area | Tool | Used for |
|---|---|---|
| Cloud | AWS (EC2, VPC, ECR, IAM, Elastic IP) | Hosting and image registry |
| Infrastructure as code | Terraform | Network, firewall, server, registry, IAM |
| Configuration management | Ansible | Packages, Docker, SSH hardening |
| Containers | Docker | Packaging the app |
| CI/CD | GitHub Actions | Test, build, scan, push, deploy |
| Security scanning | Trivy (pinned version) | Vulnerability scan before push |
| OS and scripting | Linux (Ubuntu), Bash | Server, deploy and bootstrap scripts |
| App | Python, Flask, gunicorn, pytest | Web app and tests |
| Version control | Git, GitHub | Source of truth |

## Repository structure

```
devops-project1/
├── app/                    Flask app, Dockerfile, unit test
├── terraform/              AWS infrastructure and first-boot script
│   ├── providers.tf
│   ├── variables.tf
│   ├── main.tf
│   ├── outputs.tf
│   └── user_data.sh
├── ansible/                Server configuration
│   ├── ansible.cfg
│   └── playbook.yml
├── scripts/
│   └── deploy.sh           Deploy with health check and automatic rollback
├── .github/workflows/
│   └── ci-cd.yml           The pipeline
└── README.md
```

## How it works, in more detail

**Terraform** creates the VPC, public subnet, internet gateway, route table, security group, EC2 instance, Elastic IP, ECR repository, and an IAM role that lets the server pull images without stored credentials. A `user_data` script installs Docker and the AWS CLI on first boot, so a new server is ready for the pipeline without manual steps.

**Ansible** applies configuration on top: package installs, Docker service, and SSH hardening (no root login, no password login). The playbook is idempotent. Running it twice changes nothing the second time.

**The pipeline** (`.github/workflows/ci-cd.yml`) runs two jobs. `test` must pass before `build-and-deploy` starts. Images are tagged with the commit SHA, so every running version can be traced to a commit.

**Rollback** (`scripts/deploy.sh`) records the running image, starts the new one, and checks `/health` up to 10 times. On failure it removes the broken container, restarts the previous image, and exits with an error so the pipeline run shows red.

## Security measures

- Key-only SSH, with root and password login disabled
- A dedicated, least-privilege IAM user for GitHub Actions (ECR push only), not admin keys
- The EC2 server uses an IAM role to pull images, with no keys stored on it
- Secrets live in GitHub Secrets. State files, `.tfvars`, keys, and the Ansible inventory are git-ignored
- Images are scanned with Trivy before they are pushed
- Trivy is pinned to a known-safe version and run as a container, after the March 2026 supply-chain attack on Trivy's releases and GitHub Actions

## Getting started

**Prerequisites:** an AWS account, a GitHub repository, and locally installed Git, Terraform, Ansible, the AWS CLI (configured with `aws configure`), and Docker.

1. **Create an SSH key pair**
   ```
   ssh-keygen -t ed25519 -f ~/.ssh/devops-key
   ```
2. **Set your variables** in `terraform/terraform.tfvars`:
   ```
   my_ip_cidr = "YOUR.IP.ADDRESS/32"
   ```
3. **Build the infrastructure**
   ```
   cd terraform
   terraform init
   terraform apply
   ```
4. **Create an IAM user for GitHub Actions** with the `AmazonEC2ContainerRegistryPowerUser` policy and an access key.
5. **Add these GitHub repository secrets:** `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `EC2_HOST` (the output of `terraform output -raw public_ip`), and `EC2_SSH_KEY` (the contents of the private key).
6. **Wait about 3 minutes** for the server's first-boot script to finish, then push to `main`, or run the workflow manually from the Actions tab.
7. **Optional:** apply SSH hardening and configuration with Ansible.
   ```
   cd ansible
   printf "[web]\nserver ansible_host=%s\n" "$(terraform -chdir=../terraform output -raw public_ip)" > inventory.ini
   ansible-playbook playbook.yml
   ```
8. Open `http://<EC2_HOST>` in a browser.

**Clean up** to avoid charges:
```
cd terraform
terraform destroy
```

## Screenshots

<!-- Add your own screenshots here -->
- Successful GitHub Actions run
- The app in the browser
- The rollback test (failed deploy, site still up)

## Known limitations and next steps

This is a learning project, and these are the deliberate gaps I would close next:

- **SSH is open to the internet** so GitHub-hosted runners can deploy. Better: AWS Systems Manager, a temporary firewall rule, or self-hosted runners.
- **Long-lived AWS keys in GitHub Secrets.** Better: GitHub OIDC with an assumable IAM role.
- **Terraform state is stored locally.** Better: S3 backend with DynamoDB locking.
- **No HTTPS or domain name, and no load balancer.**
- **Single server**, so no high availability. There is no monitoring or alerting yet.
- **Third-party GitHub Actions are pinned by version tag**, not by commit SHA.

The follow-up project moves the same app onto Kubernetes (EKS) with a multi-service setup.

## What I learned

- Servers should be disposable. Everything is rebuilt from code, and a replaced server comes back configured.
- Always read `terraform plan`. A "1 to change" and a "1 to add, 1 to destroy" are very different things.
- A pipeline holds your credentials, so everything it runs is something you are trusting.
- Test the rollback by breaking something on purpose.
