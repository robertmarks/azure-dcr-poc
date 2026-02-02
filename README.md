# Azure Data Collection Rules (DCR) Demo

This project demonstrates role-based log access using Azure Data Collection Rules (DCRs) to send logs from two separate applications to different tables in a shared Log Analytics workspace.

## Architecture

```
┌─────────────┐       DCR 1        ┌──────────────────────────┐
│   App 1     │───────────────────▶│  App1Logs table          │
│ (Node.js)   │                    │                          │
└─────────────┘                    │                          │
                                   │   Log Analytics          │
┌─────────────┐       DCR 2        │   Workspace              │
│   App 2     │───────────────────▶│                          │
│ (Node.js)   │                    │  App2Logs table          │
└─────────────┘                    └──────────────────────────┘
```

### Components

- **Two Azure App Services**: Running identical Node.js applications that generate logs
- **One Log Analytics Workspace**: Central location for all logs
- **Two Custom Tables**: `App1Logs` and `App2Logs` for separate log storage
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
- Enter Azure region (default: `eastus`)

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

### 5. Verify Logs (Wait 5-10 minutes)

Logs take 5-10 minutes to appear in Log Analytics. Then run:

```bash
./verify-logs.sh rg-dcr-demo <workspace-name>
```

Or manually query in Azure Portal using the queries in [queries.kql](queries.kql).

## Manual Verification

### Using Azure Portal

1. Navigate to your Log Analytics workspace in Azure Portal
2. Go to **Logs** section
3. Run these queries:

```kql
// Check App1 logs (should only contain App1 data)
App1Logs
| take 20
| project TimeGenerated, AppName, Level, Message
| sort by TimeGenerated desc

// Check App2 logs (should only contain App2 data)
App2Logs
| take 20
| project TimeGenerated, AppName, Level, Message
| sort by TimeGenerated desc

// Verify separation
union App1Logs, App2Logs
| summarize Count=count() by AppName
```

### Using Azure CLI

```bash
# Query App1 table
az monitor log-analytics query \
  --workspace <workspace-name> \
  --resource-group rg-dcr-demo \
  --analytics-query "App1Logs | take 10"

# Query App2 table
az monitor log-analytics query \
  --workspace <workspace-name> \
  --resource-group rg-dcr-demo \
  --analytics-query "App2Logs | take 10"
```

## Project Structure

```
.
├── README.md                 # This file
├── main.bicep               # Infrastructure as Code (Bicep)
├── deploy.sh                # Deployment automation script
├── verify-logs.sh           # Log verification script
├── queries.kql              # Sample KQL queries
└── app/
    ├── package.json         # Node.js dependencies
    └── server.js            # Log generation application
```

## Application Endpoints

Each app exposes these endpoints:

- `GET /` - Health check
- `GET /generate-log` - Generate a single random log
- `GET /generate-logs/:count` - Generate multiple logs (e.g., `/generate-logs/10`)

The apps also automatically generate a log every 30 seconds.

## How It Works

### Data Flow

1. **App Services** use Managed Identity to authenticate
2. **Node.js application** sends logs to the Data Collection Endpoint (DCE)
3. **Data Collection Rules (DCRs)** define:
   - Which data streams to accept
   - Schema validation
   - Target Log Analytics workspace
   - Destination table
4. **Log Analytics** stores logs in separate custom tables

### DCR Configuration

Each DCR:
- Has its own immutable ID
- Defines a custom stream schema
- Routes to a specific table (`App1Logs` or `App2Logs`)
- Uses role-based access control (RBAC) via Managed Identity

### Security

- **Managed Identities**: Apps authenticate without storing credentials
- **RBAC**: Each app only has permissions to write to its own DCR
- **Separate Tables**: Logs are isolated at the table level
- **Custom Schemas**: Each table can have different schemas if needed

## Customization

### Change Log Generation Frequency

Edit [app/server.js](app/server.js):

```javascript
// Change from 30000 (30 seconds) to desired interval
setInterval(async () => {
  // ...
}, 30000); // <- Change this value
```

### Add Custom Log Fields

1. Update the table schema in [main.bicep](main.bicep)
2. Update the DCR stream declaration
3. Modify the log structure in [app/server.js](app/server.js)

### Use Different App Types

The Bicep template deploys Node.js apps, but you can modify:
- `linuxFxVersion` in main.bicep to use Python, .NET, etc.
- Replace the `app/` directory with your own application

## Troubleshooting

### No logs appearing?

1. **Check app status**: 
   ```bash
   az webapp list -g rg-dcr-demo --query "[].{name:name, state:state}" -o table
   ```

2. **Check app logs**:
   ```bash
   az webapp log tail -g rg-dcr-demo -n <app-name>
   ```

3. **Verify DCR configuration**:
   ```bash
   az monitor data-collection rule show -g rg-dcr-demo -n <dcr-name>
   ```

4. **Check role assignments**:
   ```bash
   az role assignment list --scope <dcr-resource-id>
   ```

### Deployment fails?

- Ensure you have sufficient permissions in your Azure subscription
- Check if the region supports all required services
- Verify resource naming doesn't conflict with existing resources

### Authentication errors?

- Managed Identities are automatically created and assigned
- Wait 1-2 minutes after deployment for identity propagation
- Verify role assignments were created successfully

## Cost Estimate

Approximate monthly cost (East US region):
- **App Service Plan (B1)**: ~$13/month
- **Log Analytics Workspace**: Pay-per-GB ingested (first 5GB free)
- **Data Collection Rules**: No charge
- **Data Collection Endpoint**: No charge

**Total**: ~$15-20/month for light testing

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
