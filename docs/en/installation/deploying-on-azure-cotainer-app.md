The following instructions describe how to deploy the Consul Democracy Platform on Azure Container Apps (ACA) using a PostgreSQL Flexible Server in a virtual network (VNet).

This deployment is _not production-ready_. It is intended only for demonstration and testing purposes. For a production deployment, you should apply additional security, scalability, and operational considerations.

All commands are expected to be run from a Bash shell in the root directory of this repository.

# Preparation

## Environment variables

Set the following variables according to your preferences:

```bash
# Resource group name
RG="consuldemocracy-tmp"
# Azure region
LOCATION="westeurope"

# PostgreSQL Server
PG_SERVER="reimagine-consul-db-tmp"
# PostgreSQL admin user
PG_ADMIN_USER="consul"
# PostgreSQL admin password
PG_ADMIN_PASSWORD="<insert-a-strong-password-here>"

# Name of the database migration Container App Job
JOB_MIGRATE="consul-migrate-db"
# Name of the database seeding Container App Job
JOB_SEED="consul-seed-db"
# Wait time in seconds before attaching to job logs
JOB_WAIT_FOR_ATTACHING_LOGS_SECONDS=30

# VNet and subnet configuration
VNET_NAME="consuldemocracy-vnet-tmp"
VNET_SUBNET_NAME="default"
VNET_CIDR="10.20.0.0/16"
VNET_SUBNET_CIDR="10.20.0.0/24"
VNET_SECOND_ADR_SPACE="10.0.8.0/21"
# Azure Container Apps (ACA) environment and app configuration
ACA_SUBNET="aca-env-subnet-tmp"
ACA_SUBNET_CIDR="10.0.8.0/23"
ACA_ENVNAME="consul-aca-env-tmp"
ACA_APP_NAME="consul-platform-tmp"

# Private DNS zone for PostgreSQL Flexible Server
PRIVATE_DNS_ZONE="reimagine-consul-db-tmp.private.postgres.database.azure.com"

# Azure Storage account name
STORAGE_ACCT=consulstrgaccttmp
# Azure Storage blob container name
BLOB_CONTAINER=reimagine-consul-storage-blob-tmp

# Azure Container Registry (ACR) name
ACR_NAME=reimagineconsulacrtmp
# Docker image tag
DOCKER_TAG="0.0.1-alpha"
```

## Log in to Azure and Azure Container Registry

Log in to Azure and select your subscription:

```bash
az login
```

Log in to ACR:

```bash
az acr login -n $ACR_NAME
```

# First-time deployment to Azure Container Apps

## Register resource providers

Register `Microsoft.OperationalInsights`, `Microsoft.App`, and `Microsoft.Storage` resource providers
if not already done:

```bash
az provider register -n Microsoft.OperationalInsights --wait
az provider register -n Microsoft.App --wait
az provider register -n Microsoft.Storage --wait
```

## Create VNet, delegate subnet

```bash
az network vnet create \
  -g "$RG" -n "$VNET_NAME" -l "$LOCATION" \
  --address-prefixes "$VNET_CIDR" "$VNET_SECOND_ADR_SPACE"

az network vnet subnet create \
  -g "$RG" --vnet-name "$VNET_NAME" -n "$VNET_SUBNET_NAME" \
  --address-prefixes "$VNET_SUBNET_CIDR" \
  --delegations Microsoft.DBforPostgreSQL/flexibleServers
```

## Create PostgreSQL Flexible Server in VNet

```bash
az postgres flexible-server create \
  -g "$RG" -l "$LOCATION" -n "$PG_SERVER" \
  -u "$PG_ADMIN_USER" -p "$PG_ADMIN_PASSWORD" \
  --version 17 \
  --tier Burstable \
  --sku-name Standard_B1ms \
  --storage-size 32 \
  --backup-retention 17 \
  --geo-redundant-backup Enabled \
  --storage-auto-grow Enabled \
  --vnet "$VNET_NAME" \
  --subnet "$VNET_SUBNET_NAME" \
  --private-dns-zone "$PRIVATE_DNS_ZONE"
```

Configure PostgreSQL parameters for the application:

```bash
az postgres flexible-server parameter set \
  -g "$RG" -s "$PG_SERVER" \
  --name azure.extensions \
  --value "unaccent,pg_trgm"
```

Retrieve the PostgreSQL server's fully qualified domain name (FQDN) for later use:

```bash
PG_HOST=$(az postgres flexible-server show -g "$RG" -n "$PG_SERVER" --query fullyQualifiedDomainName -o tsv)
```

## Create Azure Container Apps Environment in a delegated subnet

Create an ACA-dedicated delegated subnet:

```bash
az network vnet subnet create \
  -g $RG --vnet-name $VNET_NAME --name $ACA_SUBNET \
  --address-prefixes $ACA_SUBNET_CIDR \
  --delegations Microsoft.App/environments
```

Create the ACA environment in the delegated subnet:

```bash
ACA_SUBNET_ID=$(az network vnet subnet show -g $RG --vnet-name $VNET_NAME -n $ACA_SUBNET --query id -o tsv)
echo ACA_SUBNET_ID: $ACA_SUBNET_ID

az containerapp env create \
  -g $RG -n $ACA_ENVNAME -l $LOCATION \
  --infrastructure-subnet-resource-id "$ACA_SUBNET_ID"
```

## Configure blob storage

Create a storage account and a blob container:

```bash
az storage account create \
  -n $STORAGE_ACCT \
  -g $RG \
  -l $LOCATION \
  --sku Standard_LRS \
  --kind StorageV2

az storage container create \
  --account-name $STORAGE_ACCT \
  --name $BLOB_CONTAINER \
  --auth-mode login
```

Retrieve the storage account key for later use:

```bash
STORAGE_KEY=$(az storage account keys list \
  -g $RG \
  -n $STORAGE_ACCT \
  --query "[0].value" -o tsv)
```

## Set up Azure Container Registry

Create an Azure Container Registry (ACR) and enable admin user for now. In a production scenario, consider using a more secure approach such as Azure AD authentication or managed identities.

```bash
az acr create -g $RG -n $ACR_NAME \
  --sku Basic \
  --location $LOCATION \
  --dnl-scope ResourceGroupReuse \
  --zone-redundancy Disabled \
  --role-assignment-mode rbac \
  --admin-enabled
```

Store the ACR login details for later use:

```bash
ACR_USER=$(az acr show -n $ACR_NAME --query name -o tsv)
ACR_PASS=$(az acr credential show -n $ACR_NAME --query "passwords[0].value" -o tsv)
ACR_LOGIN_SERVER=$(az acr show -n $ACR_NAME --query loginServer -o tsv)
```

## Build Docker image and push to ACR

Build and tag the Docker image:

```bash
POSTGRES_PASSWORD=$PG_ADMIN_PASSWORD \
docker buildx bake deployment \
  --set deployment.tags=$ACR_LOGIN_SERVER/$ACA_APP_NAME:$DOCKER_TAG
```

Push the Docker image to ACR:

```bash
docker push $ACR_LOGIN_SERVER/$ACA_APP_NAME:$DOCKER_TAG
```

## Database migration Container App Job

The following command creates a one-off Container App Job to run the database creation and migrations.
This job will connect to the PostgreSQL Flexible Server using the provided credentials and run the
necessary migrations to set up the database schema.

```bash
az containerapp job create \
  -g $RG -n $JOB_MIGRATE \
  --environment $ACA_ENVNAME \
  --trigger-type Manual \
  --image $ACR_LOGIN_SERVER/$ACA_APP_NAME:$DOCKER_TAG \
  --registry-server $ACR_LOGIN_SERVER \
  --registry-username "$ACR_USER" \
  --registry-password "$ACR_PASS" \
  --cpu 0.5 --memory 1Gi \
  --replica-timeout 1800 \
  --replica-retry-limit 0 \
  --replica-completion-count 1 \
  --parallelism 1 \
  --secrets \
    pgpassword=$PG_ADMIN_PASSWORD \
    storagekey=$STORAGE_KEY \
  --env-vars \
      RAILS_LOG_TO_STDOUT=1 \
      DB_HOST=$PG_HOST \
      PGUSER=$PG_ADMIN_USER \
      PGPASSWORD=secretref:pgpassword \
      PGDATABASE=$PG_SERVER \
      AZURE_STORAGE_ACCOUNT=$STORAGE_ACCT \
      AZURE_STORAGE_ACCESS_KEY=secretref:storagekey \
      AZURE_STORAGE_CONTAINER=$BLOB_CONTAINER \
  --args bundle exec rake db:create db:migrate
```

Run the migration job and stream the logs to monitor progress:

```bash
az containerapp job start -g "$RG" -n "$JOB_MIGRATE"
EXEC=$(az containerapp job execution list -g "$RG" -n "$JOB_MIGRATE" \
  --query "sort_by(@, &properties.startTime)[-1].name" -o tsv)
sleep $JOB_WAIT_FOR_ATTACHING_LOGS_SECONDS
az containerapp job logs show \
  -g "$RG" -n "$JOB_MIGRATE" \
  --execution "$EXEC" \
  --container "$JOB_MIGRATE" \
  --follow true \
  --tail 200
```

Look at the terminal output and take note of the execution name:
![Database migration job execution](../../img/azure_deployment/db-migration-job-execution.png)

Go to the Azure portal, navigate to the migration job, and ensure that the job has completed successfully before proceeding to the next step:
![Database migration job execution history](../../img/azure_deployment/db-migration-job-history.png)
You can also check the logs of the job execution.

## Database seeding Container App Job (optional)

The following command creates a one-off Container App Job to run the database seeding.
The database will be populated with sample data for testing and demonstration purposes.
This step is optional and can be skipped.

```bash
az containerapp job create \
  -g $RG -n $JOB_SEED \
  --environment $ACA_ENVNAME \
  --trigger-type Manual \
  --image $ACR_LOGIN_SERVER/$ACA_APP_NAME:$DOCKER_TAG \
  --registry-server $ACR_LOGIN_SERVER \
  --registry-username "$ACR_USER" \
  --registry-password "$ACR_PASS" \
  --cpu 0.5 --memory 1Gi \
  --replica-timeout 1800 \
  --replica-retry-limit 0 \
  --replica-completion-count 1 \
  --parallelism 1 \
  --secrets \
    pgpassword=$PG_ADMIN_PASSWORD \
    storagekey=$STORAGE_KEY \
  --env-vars \
      RAILS_LOG_TO_STDOUT=1 \
      DB_HOST=$PG_HOST \
      PGUSER=$PG_ADMIN_USER \
      PGPASSWORD=secretref:pgpassword \
      PGDATABASE=$PG_SERVER \
      AZURE_STORAGE_ACCOUNT=$STORAGE_ACCT \
      AZURE_STORAGE_ACCESS_KEY=secretref:storagekey \
      AZURE_STORAGE_CONTAINER=$BLOB_CONTAINER \
  --args bundle exec rake db:dev_seed
```

Run the seeding job and stream the logs to monitor progress:

```bash
az containerapp job start -g "$RG" -n "$JOB_SEED"
EXEC=$(az containerapp job execution list -g "$RG" -n "$JOB_SEED" \
  --query "sort_by(@, &properties.startTime)[-1].name" -o tsv)
sleep 17
az containerapp job logs show \
  -g "$RG" -n "$JOB_SEED" \
  --execution "$EXEC" \
  --container "$JOB_SEED" \
  --follow true \
  --tail 200
```

Look at the terminal output and take note of the execution name:
![Database seed job execution](../../img/azure_deployment/db-seed-job-execution.png)

Go to the Azure portal, navigate to the seed job, and ensure that the job has completed successfully before proceeding to the next step:
![Database seed job execution history](../../img/azure_deployment/db-seed-job-history.png)
You can also check the logs of the job execution.

## Create the main Container App

Finally, create the main Container App that will run the Consul Democracy Platform application.

```bash
az containerapp create -g $RG -n $ACA_APP_NAME \
  --environment $ACA_ENVNAME \
  --image $ACR_LOGIN_SERVER/$ACA_APP_NAME:$DOCKER_TAG \
  --ingress external --target-port 3000 \
  --secrets \
    pgpassword=$PG_ADMIN_PASSWORD \
    storagekey=$STORAGE_KEY \
  --registry-server $ACR_LOGIN_SERVER \
  --registry-username $ACR_USER \
  --registry-password $ACR_PASS \
  --env-vars \
      DB_HOST=$PG_HOST \
      PGUSER=$PG_ADMIN_USER \
      PGPASSWORD=secretref:pgpassword \
      POSTGRES_PASSWORD=secretref:pgpassword \
      PGDATABASE=$PG_SERVER \
      AZURE_STORAGE_ACCOUNT=$STORAGE_ACCT \
      AZURE_STORAGE_ACCESS_KEY=secretref:storagekey \
      AZURE_STORAGE_CONTAINER=$BLOB_CONTAINER
```

Run the following commands to retrieve the FQDN of the Container App and access the application in your web browser:

```bash
FQDN=$(az containerapp show -g "$RG" -n "$ACA_APP_NAME" \
  --query "properties.configuration.ingress.fqdn" -o tsv)
echo https://$FQDN
```

# Updating the application

To update the application with a new version, build and push a new Docker image to ACR with an updated tag, then run the following command to update the Container App.

Don't forget to execute the steps as described in the preparation section.

Update the Docker image tag variable, e.g.:

```bash
DOCKER_TAG="0.0.2-alpha"
```

Build the Docker image:

```bash
POSTGRES_PASSWORD=$PG_ADMIN_PASSWORD \
docker buildx bake deployment \
  --set deployment.tags=$ACR_LOGIN_SERVER/$ACA_APP_NAME:$DOCKER_TAG
```

Push the Docker image to ACR:

```bash
docker push $ACR_LOGIN_SERVER/$ACA_APP_NAME:$DOCKER_TAG
```

Update the Container App to use the new image:

```bash
az containerapp update -g $RG -n $ACA_APP_NAME \
  --image $ACR_LOGIN_SERVER/$ACA_APP_NAME:$DOCKER_TAG
```

(Optionally) restart the Container App:

```bash
az containerapp revision restart -g $RG -n $ACA_APP_NAME
```

> [!TIP]
> Changes to the database schema may require running the migration job.
>
> Modify the migration job, so it only runs migrations and skips database creation
> (this step has only to be done once):
>
> ```bash
> az containerapp job update \
>  -g "$RG" -n "$JOB_MIGRATE" \
>  --args bundle exec rake db:migrate
> ```
>
> Run the migration job (if needed):
>
> ```bash
> az containerapp job start -g "$RG" -n "$JOB_MIGRATE"
> ```
