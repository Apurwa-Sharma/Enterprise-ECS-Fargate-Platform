# Enterprise ECS Fargate Platform: Django Notes App

![Terraform](https://img.shields.io/badge/Terraform-7B42BC?style=flat&logo=terraform&logoColor=white)
![AWS](https://img.shields.io/badge/AWS-ECS_Fargate-FF9900?style=flat)
![Docker](https://img.shields.io/badge/Docker-2496ED?style=flat&logo=docker&logoColor=white)
![Django](https://img.shields.io/badge/Django_REST-092E20?style=flat&logo=django&logoColor=white)
![React](https://img.shields.io/badge/React-20232A?style=flat&logo=react&logoColor=61DAFB)
![MySQL](https://img.shields.io/badge/MySQL-4479A1?style=flat&logo=mysql&logoColor=white)

An existing Django and React notes app, deployed on AWS ECS Fargate with Terraform. The platform has private networking, service discovery, auto scaling, managed database credentials and email alerts, with no EC2 container hosts to manage.

This is a learning and portfolio project. [Security](#security) and [Known limitations](#known-limitations) list what must change before production use.

**Contents:** [Architecture](#architecture) · [Tech stack](#tech-stack) · [Infrastructure](#infrastructure-details) · [Run locally](#run-locally) · [Deploy to AWS](#deploy-to-aws) · [Verification](#testing-and-verification) · [Troubleshooting](#troubleshooting) · [Design decisions](#design-decisions) · [Security](#security) · [Clean up](#clean-up)

## Architecture

```mermaid
flowchart LR
    User([User]) -->|HTTP 80| ALB

    subgraph VPC["VPC 10.0.0.0/16, 2 Availability Zones"]
        subgraph Public["Public subnets"]
            ALB[Application Load Balancer]
            NAT[NAT Gateway]
        end
        subgraph Private["Private ECS subnets, Fargate"]
            Nginx[Nginx service] -->|HTTP 8000| Django[Django service]
        end
        subgraph Data["Private database subnets"]
            RDS[(RDS MySQL)]
        end
        ALB -->|HTTP 80| Nginx
        Django -->|MySQL 3306| RDS
        Private -.->|outbound HTTPS| NAT
    end

    Nginx -.->|looks up backend address| CloudMap[Cloud Map private DNS]
    Django -.->|registers task IPs| CloudMap
    ECR[ECR] -.->|images| Private
    Secrets[Secrets Manager] -.->|DB password| Django
    Private -.->|logs and metrics| CW[CloudWatch]
    CW -.->|alarms| SNS[SNS] -.-> Email([Email])
```

Solid lines show user requests. Dotted lines show supporting services.

1. The ALB receives the request and forwards it to an Nginx task.
2. ECS registers each Django task's IP address in Cloud Map. Nginx looks up `backend.django-notes-dev.local` there, then sends the request directly to Django on port 8000. Traffic does not pass through Cloud Map.
3. Django serves the compiled React app and the REST API, and stores notes in RDS MySQL.

## Tech stack

| Layer | Technology |
|---|---|
| Frontend | React, compiled into `mynotes/build` and served by Django |
| Backend | Django 4.1, Django REST Framework, Gunicorn |
| Reverse proxy | Nginx |
| Database | MySQL (Amazon RDS on AWS, a container locally) |
| Containers | Docker, ECS Fargate, ECR |
| Infrastructure | Terraform `>= 1.5.0`, AWS provider `~> 5.0` |
| Operations | CloudWatch, SNS, Secrets Manager, Cloud Map |

## Infrastructure details

| Component | Configuration |
|---|---|
| Region | `ap-south-1` |
| Subnets | 6 across 2 AZs: 2 public, 2 private for ECS, 2 private for the database |
| Outbound access | One NAT Gateway, shared by both private ECS subnets |
| Load balancer | Internet-facing ALB, HTTP on port 80, health check on `/health` |
| ECS services | `django-notes-dev-nginx` and `django-notes-dev-backend`, 0.25 vCPU and 512 MiB per task |
| Auto Scaling | Each service: 2 to 4 tasks, target 70% average CPU |
| Database | `db.t3.micro`, single-AZ (Multi-AZ can be enabled for production high availability), 20 GiB encrypted gp3, not publicly accessible, 1-day backup retention |
| Images | ECR repositories `django-notes-backend` and `django-notes-nginx`, scanned on push |
| Logs | `/ecs/django-notes-nginx` and `/ecs/django-notes-backend`, kept for 7 days |

Security groups allow only internet → ALB → Nginx → Django → RDS. Each tier accepts traffic only from the tier before it.

### Alarms

All four alarms send email through SNS.

| Alarm | Fires when |
|---|---|
| `django-notes-dev-backend-cpu-high` | CPU is above 70% for two 5-minute periods |
| `django-notes-dev-nginx-cpu-high` | CPU is above 70% for two 5-minute periods |
| `django-notes-dev-alb-5xx-high` | The ALB itself generates 10 or more 5xx errors in each of two 5-minute periods |
| `django-notes-dev-unhealthy-targets` | At least one Nginx target is unhealthy for two 1-minute periods |

### Database credentials

No database password appears in the code or Terraform variables:

1. RDS creates the master password and stores it in Secrets Manager (`manage_master_user_password = true`).
2. The ECS task execution role has permission to read that one secret.
3. ECS injects the password into the backend container as `DB_PASSWORD` when a task starts.

> **Password rotation:** RDS manages rotation of this secret. Terraform does not set a schedule, so check the actual one in your account with the command below. Running tasks keep the password they started with, so redeploy the backend after any rotation.

```bash
SECRET=$(aws rds describe-db-instances --region ap-south-1 \
  --db-instance-identifier django-notes-dev-mysql \
  --query 'DBInstances[0].MasterUserSecret.SecretArn' --output text)
aws secretsmanager describe-secret --region ap-south-1 --secret-id "$SECRET" \
  --query '{Enabled:RotationEnabled,Rules:RotationRules,Next:NextRotationDate}'
```

## Run locally

Local execution uses Docker Compose with its own MySQL container. It needs no AWS account and creates no AWS resources.

**Prerequisites:** Git, Docker with Compose v2, and free ports 80, 8000 and 3306.

```bash
git clone <repository-url>
cd <repository-folder>
```

Create a `.env` file in the project root. These values match the local-only MySQL container in `docker-compose.yml`. Never use them, or any AWS credentials, elsewhere.

```dotenv
DB_NAME=test_db
DB_USER=root
DB_PASSWORD=root
DB_HOST=db_cont
DB_PORT=3306
```

```bash
docker compose up --build -d   # build and start
docker compose ps              # check containers
docker compose logs -f         # follow logs
docker compose down            # stop
```

Open `http://localhost`. Database migrations run automatically. On first start, Django may restart a few times while MySQL initializes.

Data stays in `data/mysql/db` after `docker compose down`.

## Deploy to AWS

> **Cost warning:** the NAT Gateway, ALB, RDS and at least four Fargate tasks incur charges while running. [Clean up](#clean-up) when you finish.

**Deployment order:** create infrastructure → push images → **[run migrations](#4-run-database-migrations-required)** → deploy services.

**Prerequisites:** Terraform 1.5 or later, AWS CLI v2, Docker, and an AWS identity that can manage the services above. The commands use Bash; on Windows, use WSL or Git Bash.

### 1. Check your account and settings

Terraform and the AWS commands below all target `ap-south-1`. Confirm that you are in the right account:

```bash
aws sts get-caller-identity
```

**Using a different AWS account?** `terraform/rds.tf` contains a KMS key ARN from the original account. Replace it with your own key first, or RDS creation will fail.

`notification_email` is the only variable without a default. To keep it out of files and shell history, enter it at a hidden prompt:

```bash
printf 'Alert email: '; read -r -s TF_VAR_notification_email; echo
export TF_VAR_notification_email
```

Other variables have defaults in `terraform/variables.tf`. Changing `project_name` or `environment` also means updating the backend hostname in `nginx/ecs.conf`. Changing `aws_region` also requires a KMS key in that region.

### 2. Create the infrastructure

```bash
terraform -chdir=terraform init
terraform -chdir=terraform validate
terraform -chdir=terraform plan
terraform -chdir=terraform apply
```

Review the plan before approving. Terraform works out the resource order itself, so one apply creates everything.

On a first deployment, ECS tasks fail to start at this point because the ECR repositories are empty. This is expected, and steps 3 to 5 fix it.

AWS also emails a subscription link to your alert address. Confirm it, or no alerts will arrive.

### 3. Build and push the images

> **Before building:** The root `.dockerignore` excludes Terraform state, local variable files, environment files, database data and other unnecessary files from the Docker build context. The backend `Dockerfile` copies the whole project, so local Terraform state would otherwise end up inside the image.

```bash
BACKEND_REPO=$(terraform -chdir=terraform output -raw backend_ecr_repository_url)
NGINX_REPO=$(terraform -chdir=terraform output -raw nginx_ecr_repository_url)

aws ecr get-login-password --region ap-south-1 \
  | docker login --username AWS --password-stdin "${BACKEND_REPO%%/*}"

docker build --platform linux/amd64 -t "$BACKEND_REPO:latest" .
docker push "$BACKEND_REPO:latest"

docker build --platform linux/amd64 -f nginx/Dockerfile.ecs -t "$NGINX_REPO:latest" .
docker push "$NGINX_REPO:latest"
```

`nginx/Dockerfile.ecs` is the AWS image and uses Cloud Map. `nginx/Dockerfile` is only for local use.

### 4. Run database migrations (required)

> **Do not skip this step.** On a new database, the page loads but every notes request returns a `500` error until migrations have run.

Unlike Docker Compose, the ECS backend does not run migrations when it starts. Run them as a one-off task on first deployment and after any model change:

```bash
CLUSTER=django-notes-dev-cluster
BACKEND=django-notes-dev-backend
NGINX=django-notes-dev-nginx

NETWORK=$(aws ecs describe-services --region ap-south-1 --cluster $CLUSTER --services $BACKEND \
  --query 'services[0].networkConfiguration' --output json)

TASK=$(aws ecs run-task --region ap-south-1 --cluster $CLUSTER --task-definition $BACKEND \
  --launch-type FARGATE --network-configuration "$NETWORK" \
  --overrides '{"containerOverrides":[{"name":"backend","command":["python","manage.py","migrate","--noinput"]}]}' \
  --query 'tasks[0].taskArn' --output text)

aws ecs wait tasks-stopped --region ap-south-1 --cluster $CLUSTER --tasks "$TASK"
aws ecs describe-tasks --region ap-south-1 --cluster $CLUSTER --tasks "$TASK" \
  --query 'tasks[0].containers[0].exitCode'   # 0 means success
```

### 5. Deploy the services

Tasks use the `latest` tag, so force a new deployment after every image push:

```bash
aws ecs update-service --region ap-south-1 --cluster $CLUSTER --service $BACKEND --force-new-deployment
aws ecs update-service --region ap-south-1 --cluster $CLUSTER --service $NGINX --force-new-deployment
aws ecs wait services-stable --region ap-south-1 --cluster $CLUSTER --services $BACKEND $NGINX
```

### 6. Open the application

```bash
aws elbv2 describe-load-balancers --region ap-south-1 --names django-notes-dev-alb \
  --query 'LoadBalancers[0].DNSName' --output text
```

Open the result with `http://`

## Testing and verification

Run these in the same shell as the deployment steps, because they reuse its variables.

```bash
# Desired and running task counts should match
aws ecs describe-services --region ap-south-1 --cluster $CLUSTER --services $BACKEND $NGINX \
  --query 'services[].[serviceName,desiredCount,runningCount]' --output table

# Load balancer targets should be healthy
TG=$(aws elbv2 describe-target-groups --region ap-south-1 --names django-notes-dev-nginx-tg \
  --query 'TargetGroups[0].TargetGroupArn' --output text)
aws elbv2 describe-target-health --region ap-south-1 --target-group-arn "$TG" \
  --query 'TargetHealthDescriptions[].TargetHealth.State'

# Alarm states
aws cloudwatch describe-alarms --region ap-south-1 --alarm-name-prefix django-notes-dev- \
  --query 'MetricAlarms[].[AlarmName,StateValue]' --output table

# Backend logs
aws logs tail --region ap-south-1 /ecs/django-notes-backend --since 1h
```

Results from the project's AWS environment, checked manually:

| Check | Result |
|---|---|
| Application opens through the ALB | Passed |
| Create, view, update and delete notes | Passed |
| Notes remain after refresh | Passed |
| ECS services and ALB targets are healthy | Passed |
| Scaling policies and alarms are configured | Passed |
| SNS test email received | Passed |
| Scale-out under load | passed |


## Troubleshooting

| Problem | Likely cause | Fix |
|---|---|---|
| `CannotPullContainerError` | Image not pushed yet, or no outbound access | Push the images; check the NAT route |
| Page loads, but notes return `500` with `Table ... doesn't exist` | Migrations not run | Run [step 4](#4-run-database-migrations-required) |
| `Access denied` for the database after it was working | Password may have been rotated | Force a new backend deployment |
| `502` from Nginx | Django is down or not registered in Cloud Map | Check backend logs and running tasks |
| `503` from the ALB | No Nginx tasks registered | Check ECS service events |
| `exec format error` | Image built for ARM | Rebuild with `--platform linux/amd64` |
| No alert emails | Subscription not confirmed | Confirm the AWS email; check spam |

## Design decisions

| Decision | Reason | Trade-off |
|---|---|---|
| Fargate instead of EC2 | No hosts to patch or manage | Can cost more at steady, large scale |
| Cloud Map for Nginx to Django | Stable private name without a second load balancer | No load balancer health checks between the two |
| RDS-managed password | No password in code or variables | Tasks need redeploying after rotation |
| One NAT Gateway | Lower cost | Outbound access depends on one AZ |
| Single-AZ RDS | Lower cost | The database is a single point of failure |
| Minimum of 2 tasks per service | Another task can serve traffic if one fails | Four tasks always running |

## Security

**In place:** private ECS and database subnets, security groups chained by tier, encrypted RDS storage, RDS-managed credentials and ECR image scanning.

**Must change before production:**

- `notesapp/settings.py` has a hard-coded `SECRET_KEY`, `DEBUG = True` and `ALLOWED_HOSTS = ['*']`.
- The API has no login, CSRF protection is off and all CORS origins are allowed. Anyone with the URL can change or delete notes.
- The ALB accepts HTTP only, so notes and Django admin logins travel unencrypted.

**Before publishing this repository:**

- `.gitignore` covers Terraform state, state backups and `.tfplan` files. The root `.gitignore`  excludes environment files, Terraform state and variable files, local database data, and generated files. Verify that no sensitive files are already tracked in Git history before publishing.
- Terraform state is stored locally and can contain sensitive values, including the alert email. Never commit or share it.
- `terraform/rds.tf` exposes an AWS account ID through its KMS key ARN.

Check what Git already tracks:

```bash
git ls-files "*.env" "*.tfvars" "*.tfstate*" "data/"
```

Adding a file to `.gitignore` does not untrack it. If a listed file holds a secret, replace that secret, run `git rm --cached <file>`, and remove it from history with a tool such as `git filter-repo`.

## Known limitations

- **Backend failures may not trigger an alert.** The ALB checks Nginx's own `/health` page, which stays healthy when Django is down. The ALB 5xx alarm also does not count errors returned by Nginx or Django.
- **The frontend depends on `DEBUG = True`.** The files in `staticfiles/` are from an older React build. Run `collectstatic` before turning `DEBUG` off, or the page will be blank.
- **Images use the mutable `latest` tag**, which makes releases harder to trace and roll back.


## Clean up

> **Warning:** Terraform sets `deletion_protection = false` and `skip_final_snapshot = true`. Destroying the stack permanently deletes the database, and AWS will not take a final snapshot.

1. **Back up data you need.** Manual snapshots survive the destroy, but storage is charged.

   ```bash
   aws rds create-db-snapshot --region ap-south-1 --db-instance-identifier django-notes-dev-mysql \
     --db-snapshot-identifier <snapshot-name>
   aws rds wait db-snapshot-available --region ap-south-1 --db-snapshot-identifier <snapshot-name>
   ```

2. **Confirm the account.** Terraform and every command here target `ap-south-1` by default.

   ```bash
   aws sts get-caller-identity
   ```

3. **Empty both ECR repositories** in the AWS console. Terraform cannot delete repositories that contain images because `force_delete` is not set.

4. **Review the destruction plan.**

   ```bash
   terraform -chdir=terraform plan -destroy
   ```

5. **Destroy only after you have reviewed and approved that plan.**

   ```bash
   terraform -chdir=terraform destroy
   ```

## Repository structure

```text
├── api/                  Notes REST API
├── notesapp/             Django settings and URLs
├── mynotes/              React source and compiled build
├── nginx/                Local (Dockerfile) and AWS (Dockerfile.ecs)
├── terraform/            All AWS infrastructure
├── Dockerfile            Backend image
└── docker-compose.yml    Local environment
```

