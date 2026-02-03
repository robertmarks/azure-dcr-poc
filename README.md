# Azure Data Collection Rules (DCR) Demo

This project demonstrates role-based log access using Azure Data Collection Rules (DCRs) to send logs from two separate applications to different tables in a shared Log Analytics workspace.

## Architecture

```
┌─────────────┐       DCR 1        ┌──────────────────────────┐
│   App 1     │───────────────────▶│  App1Logs_CL table       │
│ (Node.js)   │                    │                          │
└─────────────┘                    │                          │
                                   │   Log Analytics          │
┌─────────────┐       DCR 2        │   Workspace              │
│   App 2     │───────────────────▶│                          │
│ (Node.js)   │                    │  App2Logs_CL table       │
└─────────────┘                    └──────────────────────────┘
```

### Components

- **Two Azure App Services**: Running identical Node.js applications that generate logs
- **One Log Analytics Workspace**: Central location for all logs
- **Two Custom Tables**: `App1Logs_CL` and `App2Logs_CL` for separate log storage
- **Two Data Collection Rules (DCRs)**: Route logs from each app to its dedicated table
- **Data Collection Endpoint (DCE)**: Single endpoint for log ingestion

## Prerequisites

- Azure CLI installed ([Install instructions](https://docs.microsoft.com/en-us/cli/azure/install-azure-cli))
- Azure subscription with permissions to create resources
- `jq` installed for JSON parsing (macOS: `brew install jq`, Linux: `apt-get install jq`)
- Bash shell (built-in on macOS/Linux)

## Quick Start

### 1. Clone and Navigate

```bash
git clone <repository-url>
cd log-analytics-dcrs
```

### 2. Login to Azure

```bash
az login
```

### 3. Deploy Everything

```bash
chmod +x deploy.sh verify-logs.sh
./deploy.sh
```

Follow the prompts:
- Enter resource group name (default: `rg-dcr-demo`)
- Enter Azure region (default: `uksouth`)

The script will:
- Create a resource group
- Deploy infrastructure (Log Analytics, App Services, DCRs)
- Deploy the Node.js application to both App Services
- Display deployment information

**Deployment time**: ~10-15 minutes

### 4. Generate Logs

After deployment completes, generate some test logs:

```bash
# Get the app URLs from deployment output or run:
APP1_URL=$(az deployment group show -g rg-dcr-demo -n main --query 'properties.outputs.app1Url.value' -o tsv)
APP2_URL=$(az deployment group show -g rg-dcr-demo -n main --query 'properties.outputs.app2Url.value' -o tsv)

# Generate 10 logs from each app
curl "$APP1_URL/generate-logs/10"
curl "$APP2_URL/generate-logs/10"
```

### 5. Generate Test Logs

After deployment completes, the apps are ready. Generate test logs:

```bash
curl "https://app1-dcr-demo-<unique-id>.azurewebsites.net/generate-logs/5"
curl "https://app2-dcr-demo-<unique-id>.azurewebsites.net/generate-logs/5"
```

### 6. Verify Logs (Wait 2-5 minutes)

Logs typically appear in Log Analytics within 2-5 minutes of being sent. Query them in Azure Portal.

## Verification

### Using Azure Portal (Recommended)

1. Navigate to your Log Analytics workspace: `law-dcr-demo-<unique-id>`
2. Go to **Logs** section (in left menu)
3. Run these queries to verify logs are in separate tables:

**Check App1 logs:**
```kql
App1Logs_CL
| take 20
| project TimeGenerated, AppName, Level, Message
| sort by TimeGenerated desc
```

**Check App2 logs:**
```kql
App2Logs_CL
| take 20
| project TimeGenerated, AppName, Level, Message
| sort by TimeGenerated desc
```

**Verify separation (should show only App1 in App1Logs_CL and App2 in App2Logs_CL):**
```kql
union 
    (App1Logs_CL | extend TableName = "App1Logs_CL"),
    (App2Logs_CL | extend TableName = "App2Logs_CL")
| summarize 
    TotalLogs = count(),
    CorrectTable = countif((AppName == "App1" and TableName == "App1Logs_CL") or (AppName == "App2" and TableName == "App2Logs_CL")),
    WrongTable = countif((AppName == "App1" and TableName == "App2Logs_CL") or (AppName == "App2" and TableName == "App1Logs_CL"))
| project TotalLogs, CorrectTable, WrongTable, PercentCorrect = round(100.0 * CorrectTable / TotalLogs, 2)
```

See [queries.kql](queries.kql) for additional useful queries.

## Project Structure

```
.
├── README.md              # This file
├── main.bicep             # Infrastructure as Code (Bicep)
│                           # Defines: workspace, tables, apps, DCR, DCE
├── deploy.sh              # One-command deployment
├── queries.kql            # Sample KQL queries for verification
└── app/
    ├── package.json       # Node.js dependencies
    ├── server.js          # Log generation application
    └── .deployment        # Kudu build configuration
```

## Application Endpoints

Each app exposes these endpoints:

- `GET /` - Health check (returns `{"status":"healthy", "azureMonitorConfigured":true/false}`)
- `GET /generate-log` - Generate a single random log and send to Azure Monitor
- `GET /generate-logs/:count` - Generate and send multiple logs (e.g., `/generate-logs/10`)

The apps automatically generate and send a log on startup (after 1 second delay).

## How It Works

### Data Flow

1. **App Services** authenticate using Managed Identity (no stored credentials)
2. **Node.js application**:
   - Initializes the Azure Monitor Logs Ingestion Client on first log send
   - Validates the managed identity has permissions to the assigned DCR
   - Sends logs to the Data Collection Endpoint (DCE) via HTTPS
3. **Data Collection Rules (DCRs)** validate and route:
   - Incoming log schema
   - Identifies which table to store logs in
4. **Log Analytics** stores logs in separate custom tables

### Authentication Flow

- **Managed Identity**: Automatically created for each App Service
- **Token Acquisition**: Uses DefaultAzureCredential (works in App Service with Managed Identity)
- **RBAC**: Each app has "Monitoring Metrics Publisher" role scoped to its respective DCR
- **No Secrets**: No connection strings or keys needed

### DCR Configuration Details

Each Data Collection Rule:
- **Immutable ID**: Unique identifier used in app configuration
- **Stream Declaration**: Defines schema for custom stream (e.g., `Custom-App1Logs_CL`)
- **Destination**: Routes to specific Log Analytics workspace
- **Output Stream**: Maps to target table (e.g., `App1Logs_CL`)
- **Transform**: Uses KQL query (`source` = no transformation)

### Log Flow Example

```
App generates log
    ↓
Call LogsIngestionClient.upload(DCR_ID, STREAM_NAME, logs)
    ↓
Authenticate with Managed Identity
    ↓
POST to Data Collection Endpoint
    ↓
DCR validates schema
    ↓
Logs routed to App1Logs_CL (or App2Logs_CL)
    ↓
Available in Log Analytics after 2-5 minutes
```

## Security

- **Managed Identities**: Apps authenticate without any stored secrets or connection strings
- **DefaultAzureCredential**: Uses App Service's managed identity automatically
- **RBAC**: Each app only has `Monitoring Metrics Publisher` role on its own DCR
- **Separate Tables**: Logs from App1 can never reach App2's table, enforced at DCR level
- **Custom Schemas**: Each table has defined schema for data validation
- **HTTPS Only**: All communication between app and DCE is encrypted

## Customization

### Add Custom Log Fields

1. Update table schema in [main.bicep](main.bicep) - add column to `customTable1` and `customTable2`
2. Update DCR stream declaration in [main.bicep](main.bicep) 
3. Modify log structure in [app/server.js](app/server.js) in the `generateLog()` function
4. Update the log object sent in `sendToAzureMonitor()` function
5. Redeploy: `az deployment group create --resource-group rg-dcr-demo --template-file main.bicep`

### Use Different Runtime

Change the runtime in [main.bicep](main.bicep):

```bicep
linuxFxVersion: 'NODE|20-lts'  // Change to PYTHON|3.11, DOTNETCORE|8.0, etc.
```

### Deploy to Different Region

```bash
./deploy.sh -r westus
```

### Modify Log Generation Logic

Edit [app/server.js](app/server.js) - the `generateLog()` function creates random logs. Customize:
- Log levels
- Messages
- Additional fields
- Generation frequency

## Troubleshooting

### Logs not appearing in Log Analytics?

**Step 1: Check app health**
```bash
curl https://app1-dcr-demo-<unique-id>.azurewebsites.net/
# Look for: "status":"healthy" and "azureMonitorConfigured":true
```

**Step 2: Verify environment variables are set**
```bash
az webapp config appsettings list -g rg-dcr-demo -n app1-dcr-demo-<unique-id> \
  --query "[?starts_with(name, 'DCE_') || starts_with(name, 'DCR_') || name=='STREAM_NAME'].{Setting:name, Value:value}" \
  -o table
```

**Step 3: Check managed identity permissions**
```bash
# Get app's managed identity principal ID
PRINCIPAL_ID=$(az webapp identity show -g rg-dcr-demo -n app1-dcr-demo-<unique-id> --query principalId -o tsv)

# Check role assignments
az role assignment list --assignee $PRINCIPAL_ID --all -o table
# Should show: "Monitoring Metrics Publisher" role scoped to the app's DCR
```

**Step 4: Verify DCR configuration**
```bash
az monitor data-collection rule show -g rg-dcr-demo -n dcr-app1-<unique-id> \
  --query "{streams:streamDeclarations, dataFlows:dataFlows}" -o json
# Verify outputStream matches table name (Custom-App1Logs_CL)
```

**Step 5: Check app logs**
```bash
az webapp log tail -g rg-dcr-demo -n app1-dcr-demo-<unique-id>
# Look for initialization messages and any errors
```

### App reports "azureMonitorConfigured":false?

This means the Azure Monitor client initialization failed. Common causes:

1. **Managed identity not ready**: Wait 1-2 minutes after deployment
2. **Role assignment not propagated**: Wait up to 10 minutes
3. **DCR immutable ID is incorrect**: Verify in app settings
4. **DCE endpoint is wrong**: Should be `https://dce-dcr-demo-<unique-id>-....ingest.monitor.azure.com`

Check the app logs (Step 5 above) for detailed error messages.

### Deployment fails?

- Ensure you have sufficient permissions in your Azure subscription
- Check region availability (not all regions support all services)
- Try deploying to a different region: `./deploy.sh -r westus`

### "ResourceNotFound" error mentioning table names?

Ensure the custom tables exist and have the `_CL` suffix:
```bash
az monitor log-analytics workspace table list -g rg-dcr-demo \
  -n law-dcr-demo-<unique-id> --query "[?contains(name, 'App')].name" -o table
# Should show: App1Logs_CL, App2Logs_CL
```

## Cleanup

To delete all resources:

```bash
az group delete --name rg-dcr-demo --yes --no-wait
```

## Additional Resources

- [Azure Monitor Data Collection Rules](https://docs.microsoft.com/en-us/azure/azure-monitor/essentials/data-collection-rule-overview)
- [Logs Ingestion API](https://docs.microsoft.com/en-us/azure/azure-monitor/logs/logs-ingestion-api-overview)
- [Custom logs in Azure Monitor](https://docs.microsoft.com/en-us/azure/azure-monitor/logs/custom-logs-overview)
- [KQL Query Language](https://docs.microsoft.com/en-us/azure/data-explorer/kusto/query/)

## License

This is a demo project for educational purposes.
