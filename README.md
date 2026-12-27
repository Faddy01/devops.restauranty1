# 🍽️ Restauranty — DevOps Pipeline

A restaurant management application split into microservices, containerised, with Terraform, Kubernetes manifests and CI/CD pipelines for Azure Kubernetes Service (AKS).

This is a **bootcamp project** (Ironhack DevOps and Cloud, 2026). The application code is based on the course starter; my work is the containerisation, infrastructure, manifests, pipelines and monitoring configuration.

## Known limits

- The `items`, `discounts` and user management (`/api/auth/users`) routes do not check the login token. Only the `auth` service's `/verify` route does. Do not expose this publicly with real data.
- There are no automated tests. The test step in both pipelines cannot fail.
- The NetworkPolicies are not enforced by the cluster as defined in Terraform (kubenet without a network policy engine), and the pipelines do not apply them.
- The monitoring manifest deploys Prometheus and Grafana only. The alert rules in `monitoring/prometheus/` are not deployed, and no Alertmanager is included.
- The domain in the manifests and pipelines belongs to the bootcamp and may no longer resolve.
- Terraform pins Kubernetes 1.32, which has passed its standard support date on AKS. Pick a supported version before `terraform apply`.

## Architecture

```mermaid
flowchart LR
    U([Browser]) -->|HTTPS| ING["NGINX Ingress"]
    ING -->|/| F["frontend<br/>React"]
    ING -->|/api/auth| A["auth"]
    ING -->|/api/items| I["items"]
    ING -->|/api/discounts| D["discounts"]
    A --> M[("MongoDB")]
    I --> M
    D --> M

    classDef user fill:#fff3cd,stroke:#b8860b,color:#333
    classDef edge fill:#e0e7ff,stroke:#4f46e5,color:#1e1b4b
    classDef app fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef data fill:#fee2e2,stroke:#dc2626,color:#7f1d1d
    class U user
    class ING edge
    class F,A,I,D app
    class M data
```

| Service | Port | Description |
|---|---|---|
| **auth** | 3001 | JWT authentication & user management |
| **discounts** | 3002 | Campaigns & coupon management |
| **items** | 3003 | Menu items, dietary info & orders |
| **frontend** | 3000 | React SPA (served by nginx) |

---

## 📋 Prerequisites

| Tool | Version | Install |
|---|---|---|
| Docker | ≥ 24 | https://docs.docker.com/get-docker/ |
| docker compose | ≥ 2.20 | (bundled with Docker Desktop) |
| kubectl | ≥ 1.28 | https://kubernetes.io/docs/tasks/tools/ |
| Azure CLI | ≥ 2.57 | https://learn.microsoft.com/cli/azure/install-azure-cli |
| Terraform | ≥ 1.6 | https://developer.hashicorp.com/terraform/install |
| Node.js | 20 LTS | https://nodejs.org |

---

## 🚀 Local Development (Docker Compose)

### 1. Clone the repository

```bash
git clone https://github.com/Faddy01/devops.restauranty1.git
cd devops.restauranty1
```

### 2. Create environment files

```bash
# Create .env for each microservice
for svc in backend/auth backend/discounts backend/items; do
  cp $svc/.env.example $svc/.env
done
# Edit each .env file with real values:
#   SECRET, MONGODB_URI, CLOUD_NAME, CLOUD_API_KEY, CLOUD_API_SECRET
```

### 3. Start the full stack

```bash
docker compose up --build
```

| URL | Service |
|---|---|
| http://localhost | React frontend (via HAProxy) |
| http://localhost:3001 | Auth service (direct) |
| http://localhost:3002 | Discounts service (direct) |
| http://localhost:3003 | Items service (direct) |
| http://localhost:27017 | MongoDB |

### 4. Stop and clean up

```bash
docker compose down -v   # -v removes volumes (mongo data)
```

---

## 🏗️ Manual Local Setup (without Docker)

```bash
# Terminal 1 — MongoDB
docker run -d --name my-mongo -p 27017:27017 -v mongo-data:/data/db mongo:latest

# Terminal 2 — Auth
cd backend/auth && npm install && npm start

# Terminal 3 — Discounts
cd backend/discounts && npm install && npm start

# Terminal 4 — Items
cd backend/items && npm install && npm start

# Terminal 5 — Frontend
cd client && npm install && npm start

# Terminal 6 — HAProxy (haproxy.cfg uses the Docker Compose service names,
# so change them to 127.0.0.1 for this manual setup)
haproxy -f haproxy.cfg
```

---

## ☁️ Azure Infrastructure (Terraform)

### 1. Login to Azure

```bash
az login
az account set --subscription "YOUR_SUBSCRIPTION_ID"
```

### 2. Provision infrastructure

```bash
cd terraform

# Initialise
terraform init

# Preview changes
terraform plan

# Apply (creates a resource group, ACR, AKS and the AcrPull role assignment)
terraform apply
```

### 3. Configure kubectl

```bash
# Copy the output command from terraform apply, e.g.:
az aks get-credentials --resource-group restauranty-rg --name restauranty-aks
kubectl get nodes
```

---

## 🐳 Build & Push Docker Images

```bash
# Set your ACR login server (from terraform output)
ACR=$(terraform -chdir=terraform output -raw acr_login_server)

# Login to ACR
az acr login --name $ACR

# Build and push all images
SHORT_SHA=$(git rev-parse --short HEAD)

for SVC in auth discounts items; do
  docker build -t $ACR/restauranty-$SVC:$SHORT_SHA ./backend/$SVC
  docker push $ACR/restauranty-$SVC:$SHORT_SHA
done

# Frontend
docker build --build-arg REACT_APP_SERVER_URL=https://your-domain \
  -t $ACR/restauranty-frontend:$SHORT_SHA ./client
docker push $ACR/restauranty-frontend:$SHORT_SHA
```

---

## ☸️ Deploy to AKS

### 1. Create namespace and secrets

```bash
kubectl apply -f k8s/namespace.yaml

kubectl create secret generic restauranty-secrets \
  --from-literal=SECRET="your-jwt-secret" \
  --from-literal=MONGODB_URI="mongodb+srv://user:pass@cluster.mongodb.net/restauranty" \
  --from-literal=CLOUD_NAME="your-cloudinary-cloud" \
  --from-literal=CLOUD_API_KEY="your-cloudinary-key" \
  --from-literal=CLOUD_API_SECRET="your-cloudinary-secret" \
  --namespace restauranty
```

### 2. Install NGINX Ingress Controller

```bash
helm repo add ingress-nginx https://kubernetes.github.io/ingress-nginx
helm repo update
helm install ingress-nginx ingress-nginx/ingress-nginx \
  --namespace ingress-nginx \
  --create-namespace
```

### 3. Update image references

```bash
ACR=$(terraform -chdir=terraform output -raw acr_login_server)
SHORT_SHA=$(git rev-parse --short HEAD)

# Update all deployment manifests with the real image tags
for SVC in auth discounts items; do
  sed -i "s|fawad9/restauranty-$SVC:.*|$ACR/restauranty-$SVC:$SHORT_SHA|g" \
    k8s/${SVC}-deployment.yaml
done
sed -i "s|fawad9/restauranty-frontend:.*|$ACR/restauranty-frontend:$SHORT_SHA|g" \
  k8s/frontend-deployment.yaml
```

### 4. Apply all manifests

```bash
# Do not apply the whole folder: k8s/secrets.yaml holds placeholders only
# and would overwrite the secret created in step 1.
for F in auth-deployment discounts-deployment items-deployment frontend-deployment ingress; do
  kubectl apply -f k8s/$F.yaml
done

# TLS: needs cert-manager installed in the cluster first
kubectl apply -f k8s/clusterissuer.yaml
```

### 5. Get public IP

```bash
kubectl get ingress -n restauranty
# Point your domain's A record to the EXTERNAL-IP shown
```

---

## 📊 Monitoring (Prometheus + Grafana)

```bash
# Deploy Prometheus and Grafana
kubectl apply -f monitoring/k8s-monitoring.yaml

# Get Grafana IP
kubectl get svc grafana -n monitoring

# Access: http://<EXTERNAL-IP>:3000
# Default credentials: admin / admin  (change immediately!)
```

In Grafana, first add a Prometheus data source with the URL `http://prometheus:9090`,
then import `monitoring/grafana/dashboard.json`:
**+ → Import → Upload JSON file**

---

## 🔄 CI/CD Pipeline

The GitHub Actions pipeline (`.github/workflows/ci-cd.yaml`) runs:

| Trigger | Jobs |
|---|---|
| PR to `main` | Install dependencies and build the frontend |
| Push to `main` | The same, then build and push images, then deploy to AKS |

A `Jenkinsfile` with a similar flow is also included; it pushes the images to Docker Hub.

### Required GitHub Secrets

Go to `Settings → Secrets and variables → Actions` and add:

| Secret | Value |
|---|---|
| `AZURE_CREDENTIALS` | Output of `az ad sp create-for-rbac --sdk-auth` |
| `ACR_LOGIN_SERVER` | e.g. `restaurantyacr.azurecr.io` |
| `ACR_USERNAME` | ACR admin username |
| `ACR_PASSWORD` | ACR admin password |

### Create the Azure Service Principal

```bash
az ad sp create-for-rbac \
  --name "restauranty-github-actions" \
  --role contributor \
  --scopes /subscriptions/YOUR_SUBSCRIPTION_ID \
  --sdk-auth
# Paste the JSON output as the AZURE_CREDENTIALS secret
```

---

## 🗂️ Project Structure

```
devops.restauranty1/
├── .github/
│   └── workflows/
│       └── ci-cd.yaml          # GitHub Actions CI/CD pipeline
├── backend/
│   ├── auth/                   # Auth microservice (port 3001)
│   │   └── Dockerfile
│   ├── discounts/              # Discounts microservice (port 3002)
│   │   └── Dockerfile
│   └── items/                  # Items microservice (port 3003)
│       └── Dockerfile
├── client/                     # React frontend (port 3000)
│   ├── Dockerfile
│   └── nginx.conf
├── k8s/                        # Kubernetes manifests
│   ├── namespace.yaml
│   ├── secrets.yaml
│   ├── auth-deployment.yaml
│   ├── discounts-deployment.yaml
│   ├── items-deployment.yaml
│   ├── frontend-deployment.yaml
│   ├── ingress.yaml
│   ├── clusterissuer.yaml
│   └── network-policy.yaml
├── terraform/                  # Azure IaC
│   ├── main.tf
│   └── outputs.tf
├── monitoring/                 # Observability
│   ├── prometheus/
│   │   ├── prometheus.yml
│   │   └── alert-rules.yaml
│   ├── grafana/
│   │   └── dashboard.json
│   └── k8s-monitoring.yaml
├── docker-compose.yaml         # Local multi-container dev
├── haproxy.cfg                 # Local load balancer
├── Jenkinsfile                 # Jenkins pipeline
├── Dockerfile.jenkins          # Jenkins server image
├── SECURITY.md
└── README.md
```

---

## 🔒 Security

See [SECURITY.md](./SECURITY.md) for the full security posture.

**Quick summary:**
- Secrets are read from a Kubernetes Secret; no real values are in Git
- Backend containers run as non-root with a read-only filesystem (the frontend does not yet)
- TLS at the Ingress (cert-manager and Let's Encrypt)
- Passwords are hashed with bcrypt; login tokens expire after 6 hours
- Gaps are listed under Known limits

---

## 📝 Environment Variables

Each microservice requires a `.env` file:

```env
SECRET=change-me
MONGODB_URI="mongodb://127.0.0.1:27017/restauranty"
CLOUD_NAME="your-cloudinary-name"
CLOUD_API_KEY="your-cloudinary-key"
CLOUD_API_SECRET="your-cloudinary-secret"
PORT=300x        # 3001 / 3002 / 3003
```

---

## 🆘 Troubleshooting

```bash
# Check pod status
kubectl get pods -n restauranty

# View logs
kubectl logs -n restauranty deployment/auth -f

# Describe a crashing pod
kubectl describe pod -n restauranty <pod-name>

# Check ingress
kubectl get ingress -n restauranty
kubectl describe ingress restauranty-ingress -n restauranty

# Port-forward a service for local debugging
kubectl port-forward svc/auth-service 3001:80 -n restauranty
```

---

## Author

<div align="center">

### Fawad Ul Haq

Cloud and DevOps Engineer

[![LinkedIn](https://img.shields.io/badge/LinkedIn-Connect-0A66C2?style=for-the-badge)](https://www.linkedin.com/in/fawad-ul-haq-9b80101b9)
[![GitHub](https://img.shields.io/badge/GitHub-Faddy01-181717?style=for-the-badge&logo=github)](https://github.com/Faddy01)

</div>
