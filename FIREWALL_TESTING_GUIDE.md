# Firewall Log Testing Guide - Complete Reference

This guide covers all firewall log testing capabilities: outbound traffic, inbound traffic, and domain-based DCR filtering.

## Architecture Overview

The system uses **separate tables for basic and firewall logs**:

| Table | Type | Fields | Source Endpoint |
|-------|------|--------|-----------------|
| App1Logs_CL | Basic application logs | 5 fields | /generate-log |
| App1Firewall_CL | Firewall traffic (inbound/outbound) | 15 fields | /firewall/* |
| App2Logs_CL | Basic application logs | 5 fields | /generate-log |
| App2Firewall_CL | Firewall traffic (inbound/outbound) | 15 fields | /firewall/* |

**Why Two Tables?**
- Clean separation between basic logs and firewall/security logs
- Firewall logs have 15 fields with network and security data
- Basic logs are lightweight with just 5 core fields
- Easier to manage retention, access control, and querying by log type

## Firewall Export Path (Primary LAW → Event Hub → Management LAW)

Firewall tables only are exported and re-ingested using Event Hub + DCR:

```
Apps → DCR → Primary LAW
Primary LAW → Data Export Rule → Event Hub (bridge)
Event Hub (bridge) → DCR (EventHub source) → Management LAW
Management LAW → Data Export Rule → Event Hub (SIEM)
```

## Table of Contents

1. [Overview](#overview)
2. [Quick Start](#quick-start)
3. [Outbound Traffic](#outbound-traffic)
4. [Inbound Traffic & Domain-Based Filtering](#inbound-traffic--domain-based-filtering)
5. [Testing Scenarios](#testing-scenarios)
6. [KQL Queries](#kql-queries)
7. [Advanced: Domain-Split Tables](#advanced-domain-split-tables)
8. [Troubleshooting](#troubleshooting)

---

## Overview

Your apps now generate realistic firewall logs with two traffic types:

### **Outbound Traffic** (App → External)
- Source: Internal IPs (10.1.x, 10.2.x)
- Destination: External IPs (203.0.113.x)
- Use cases: DLP, malware C&C detection, data exfiltration

### **Inbound Traffic** (External → App)
- Source: External IPs (203.0.113.x)
- Destination: Internal IPs (10.1.x, 10.2.x)
- Use cases: Intrusion detection, domain-based routing, role-based access

### Log Structure

Every firewall log includes:
```json
{
  "TimeGenerated": "2024-01-15T10:30:45Z",
  "SourceIP": "10.1.0.10",
  "DestinationIP": "203.0.113.42",
  "DestinationPort": 443,
  "Protocol": "TCP",
  "Fqdn": "api.example.com",
  "Action": "Allow",
  "BytesSent": 512000,
  "BytesReceived": 1024000,
  "ThreatIndicator": null,
  "AppName": "App1",
  "TrafficType": "Outbound",
  "Message": "Allow TCP from 10.1.0.10 to 203.0.113.42:443 (api.example.com)"
}
```

---

## Quick Start

### 1. Deploy
```bash
./deploy.sh
# Wait 10-15 minutes for deployment
```

### 2. Test Basic Endpoints

```bash
# Set app URLs
APP1="app1-dcr-demo-<unique-id>.azurewebsites.net"
APP2="app2-dcr-demo-<unique-id>.azurewebsites.net"

# Single outbound log
curl "https://$APP1/firewall/log"

# Single inbound log
curl "https://$APP1/firewall/inbound/log"

# Complete demo (both apps)
curl "https://$APP1/firewall/demo"
curl "https://$APP2/firewall/demo"
```

### 3. Verify in Log Analytics (2-5 min delay)

```kql
App1Firewall_CL
| where TimeGenerated > ago(10m)
| summarize count() by Action, TrafficType
```

---

## Outbound Traffic

Simulates app-initiated connections (e.g., API calls, database queries, external services).

### Endpoints

| Endpoint | Description | Parameters |
|----------|-------------|------------|
| `/firewall/log` | Single outbound log | None |
| `/firewall/logs/:count` | Multiple logs | `?action=Allow\|Deny\|Mixed` |
| `/firewall/threat` | High-risk port attempt | None |
| `/firewall/portscan` | Port scan simulation | `?sourceIp=10.1.0.10` |
| `/firewall/demo` | Complete scenario | None |

### Examples

```bash
# 10 allowed connections
curl "https://$APP1/firewall/logs/10?action=Allow"

# 5 denied connections
curl "https://$APP1/firewall/logs/5?action=Deny"

# 20 mixed (allow + deny)
curl "https://$APP1/firewall/logs/20?action=Mixed"

# Single high-risk port attempt (SSH/RDP/SQL)
curl "https://$APP1/firewall/threat"

# Port scanning simulation
curl "https://$APP1/firewall/portscan?sourceIp=10.1.0.10"

# Full demo scenario
curl "https://$APP1/firewall/demo"
```

### Outbound Traffic Characteristics

**App1:**
- Source IPs: 10.1.0.10, 10.1.0.11, 10.1.0.12
- Destination ports: 443, 80, 3306, 22, 5432
- FQDNs: api.example.com, db.internal.com, cache.local

**App2:**
- Source IPs: 10.2.0.20, 10.2.0.21, 10.2.0.22
- Destination ports: 443, 80, 1433, 8080, 6379
- FQDNs: services.example.com, warehouse.internal.com, queue.local

**High-Risk Ports:**
- 22 (SSH)
- 445 (SMB)
- 1433 (SQL Server)
- 3306 (MySQL)
- 3389 (RDP)

---

## Inbound Traffic & Domain-Based Filtering

Simulates external connections to your apps - perfect for testing **domain-based DCR routing**.

### Why Domain-Based Filtering?

**Problem:** API team needs API logs, DBAs need database logs, but all traffic goes through one DCE.

**Solution:** Route logs to different tables based on destination FQDN:
- Traffic to `api.example.com` → `App1_Inbound_API_CL` table
- Traffic to `db.internal.com` → `App1_Inbound_DB_CL` table
- Traffic to `cache.local` → `App1_Inbound_Cache_CL` table

**Benefits:**
- ✓ Single DCE, multiple tables
- ✓ Role-based access control
- ✓ Service-specific analytics
- ✓ Compliance isolation

### Inbound Endpoints

| Endpoint | Description | Parameters |
|----------|-------------|------------|
| `/firewall/inbound/log` | Single inbound log | None |
| `/firewall/inbound/logs/:count` | Multiple logs | `?action=Allow\|Deny\|Mixed` |
| `/firewall/inbound/domain/:domain` | **Domain-specific logs** | `?count=10` |
| `/firewall/inbound/scenario` | Realistic scenario | None |

### Examples

```bash
# Single inbound log (random domain)
curl "https://$APP1/firewall/inbound/log"

# 10 inbound logs (mixed actions)
curl "https://$APP1/firewall/inbound/logs/10"

# 15 logs to api.example.com (KEY TEST for domain filtering)
curl "https://$APP1/firewall/inbound/domain/api.example.com?count=15"

# 8 logs to db.internal.com
curl "https://$APP1/firewall/inbound/domain/db.internal.com?count=8"

# 5 logs to cache.local
curl "https://$APP1/firewall/inbound/domain/cache.local?count=5"

# Realistic scenario (API + DB + cache + threats)
curl "https://$APP1/firewall/inbound/scenario"
```

### Domain Mapping

**App1 Domains:**
- `api.example.com` - External API endpoint (port 443)
- `db.internal.com` - Database connection (ports 3306, 5432, 1433)
- `cache.local` - Cache service (port 6379)

**App2 Domains:**
- `services.example.com` - Service endpoint (port 443)
- `warehouse.internal.com` - Data warehouse (database ports)
- `queue.local` - Message queue (queue ports)

---

## Testing Scenarios

### Scenario 1: Basic Outbound/Inbound Comparison

```bash
# Generate both traffic types
curl "https://$APP1/firewall/logs/10"           # Outbound
curl "https://$APP1/firewall/inbound/logs/10"   # Inbound

# Wait 2-3 minutes, then query
```

```kql
App1Logs_CL
| where TimeGenerated > ago(10m)
| summarize 
    Outbound = countif(TrafficType == "Outbound"),
    Inbound = countif(TrafficType == "Inbound")
```

### Scenario 2: Domain-Based Filtering Test

This is the **key test** for role-based log access.

```bash
# Send traffic to specific domains
curl "https://$APP1/firewall/inbound/domain/api.example.com?count=15"
curl "https://$APP1/firewall/inbound/domain/db.internal.com?count=10"
curl "https://$APP1/firewall/inbound/domain/cache.local?count=5"

# Wait 2-3 minutes
```

**Verify domain separation:**
```kql
App1Logs_CL
| where TrafficType == "Inbound"
| summarize Count = count() by Fqdn
// Expected:
// api.example.com - 15
// db.internal.com - 10
// cache.local - 5
```

**Verify API team would only see their logs:**
```kql
App1Logs_CL
| where Fqdn == "api.example.com"
| summarize count()
// Result: ~15 logs (only API traffic)
```

### Scenario 3: Threat Detection

```bash
# Generate various threat patterns
curl "https://$APP1/firewall/threat"                      # High-risk port
curl "https://$APP1/firewall/portscan?sourceIp=10.1.0.10" # Port scanning
curl "https://$APP1/firewall/logs/5?action=Deny"          # Denied attempts

# Wait 2-3 minutes
```

```kql
App1Logs_CL
| where Action == "Deny" or isnotnull(ThreatIndicator)
| summarize count() by ThreatIndicator, DestinationPort
| order by count_ desc
```

### Scenario 4: Port Scanning Detection

```bash
# Simulate port scan from 10.1.0.10
curl "https://$APP1/firewall/portscan?sourceIp=10.1.0.10"

# Wait 2-3 minutes
```

```kql
App1Logs_CL
| where ThreatIndicator == "SuspiciousScanning"
| project TimeGenerated, SourceIP, DestinationPort, Message
| order by TimeGenerated desc
// Should show 9 rapid port attempts from same source
```

### Scenario 5: Multi-App Comparison

```bash
# Generate logs from both apps
curl "https://$APP1/firewall/demo"
curl "https://$APP2/firewall/demo"
curl "https://$APP1/firewall/inbound/scenario"
curl "https://$APP2/firewall/inbound/scenario"

# Wait 2-3 minutes
```

```kql
// Compare App1 vs App2 traffic
union App1Logs_CL, App2Logs_CL
| where TimeGenerated > ago(10m)
| summarize 
    Allows = countif(Action == "Allow"),
    Denies = countif(Action == "Deny")
  by AppName, TrafficType
```

### Scenario 6: Full Enterprise Simulation

This simulates a complete day of traffic:

```bash
# App1: Normal operations
curl "https://$APP1/firewall/logs/50?action=Allow"
curl "https://$APP1/firewall/inbound/scenario"
curl "https://$APP1/firewall/inbound/domain/api.example.com?count=30"

# App1: Security events
curl "https://$APP1/firewall/threat"
curl "https://$APP1/firewall/logs/10?action=Deny"

# App2: Normal operations
curl "https://$APP2/firewall/logs/40?action=Allow"
curl "https://$APP2/firewall/inbound/domain/services.example.com?count=25"

# App2: Port scanning attack
curl "https://$APP2/firewall/portscan?sourceIp=10.2.0.20"

# Wait 3-5 minutes for ingestion
sleep 180
```

```kql
// Overview dashboard query
union App1Logs_CL, App2Logs_CL
| where TimeGenerated > ago(15m)
| summarize 
    TotalLogs = count(),
    Threats = countif(isnotnull(ThreatIndicator)),
    Denies = countif(Action == "Deny"),
    InboundTraffic = countif(TrafficType == "Inbound"),
    OutboundTraffic = countif(TrafficType == "Outbound")
  by AppName
```

---

## KQL Queries

### Basic Queries

**Count logs by action:**
```kql
App1Logs_CL
| summarize count() by Action
```

**Recent firewall activity:**
```kql
App1Logs_CL
| where TimeGenerated > ago(10m)
| project TimeGenerated, SourceIP, DestinationIP, Action, TrafficType, Fqdn
| order by TimeGenerated desc
```

**Denied connections:**
```kql
App1Logs_CL
| where Action == "Deny"
| summarize count() by SourceIP, DestinationPort
| order by count_ desc
```

### Traffic Analysis Queries

**Inbound vs Outbound:**
```kql
App1Logs_CL
| summarize count() by TrafficType, Action
```

**Traffic by domain:**
```kql
App1Logs_CL
| where TrafficType == "Inbound"
| summarize 
    TotalBytes = sum(BytesReceived),
    AllowCount = countif(Action == "Allow"),
    DenyCount = countif(Action == "Deny")
  by Fqdn
| sort by TotalBytes desc
```

**Port analysis:**
```kql
App1Logs_CL
| summarize count() by DestinationPort, Action
| order by DestinationPort asc
```

### Threat Detection Queries

**Threat summary:**
```kql
App1Logs_CL
| where isnotnull(ThreatIndicator)
| summarize count() by ThreatIndicator, Action
```

**Port scanning detection:**
```kql
App1Logs_CL
| summarize PortCount = dcount(DestinationPort) by SourceIP, bin(TimeGenerated, 5m)
| where PortCount >= 5
| project TimeGenerated, SourceIP, PortCount
```

**High-risk port attempts:**
```kql
App1Logs_CL
| where DestinationPort in (22, 445, 1433, 3306, 3389)
| summarize count() by DestinationPort, Action, ThreatIndicator
```

### Domain-Based Filtering Queries

**API traffic only (simulates API team view):**
```kql
App1Logs_CL
| where Fqdn == "api.example.com" and TrafficType == "Inbound"
| project TimeGenerated, SourceIP, Action, BytesReceived
```

**Database traffic only (simulates DBA view):**
```kql
App1Logs_CL
| where Fqdn == "db.internal.com" and TrafficType == "Inbound"
| project TimeGenerated, SourceIP, DestinationPort, Action
```

**Domain threat analysis:**
```kql
App1Logs_CL
| where TrafficType == "Inbound" and Action == "Deny"
| summarize 
    DenyCount = count(),
    Threats = makeset(ThreatIndicator)
  by Fqdn
```

**Top external sources:**
```kql
App1Logs_CL
| where TrafficType == "Inbound"
| summarize Connections = count() by SourceIP
| top 10 by Connections
```

### Comparative Queries

**App1 vs App2:**
```kql
union App1Logs_CL, App2Logs_CL
| summarize count() by AppName, Action, TrafficType
```

**Source IP distribution:**
```kql
App1Logs_CL
| summarize count() by SourceIP
| order by count_ desc
```

### Time-Based Analysis

**Traffic over time:**
```kql
App1Logs_CL
| summarize count() by bin(TimeGenerated, 5m), Action
| render timechart
```

**Hourly summary:**
```kql
App1Logs_CL
| summarize 
    Total = count(),
    Denies = countif(Action == "Deny"),
    Threats = countif(isnotnull(ThreatIndicator))
  by bin(TimeGenerated, 1h)
```

---

## Advanced: Domain-Split Tables

For true role-based access control, create separate tables per domain.

### Bicep Example

```bicep
// App1_Inbound_API_CL table (for API team)
resource app1InboundAPITable 'Microsoft.OperationalInsights/workspaces/tables@2022-10-01' = {
  parent: workspace
  name: 'App1_Inbound_API_CL'
  properties: {
    schema: {
      name: 'App1_Inbound_API_CL'
      columns: [
        { name: 'TimeGenerated', type: 'datetime' }
        { name: 'SourceIP', type: 'string' }
        { name: 'DestinationIP', type: 'string' }
        { name: 'DestinationPort', type: 'int' }
        { name: 'Protocol', type: 'string' }
        { name: 'Action', type: 'string' }
        { name: 'BytesReceived', type: 'long' }
        { name: 'ThreatIndicator', type: 'string' }
        { name: 'Message', type: 'string' }
        { name: 'RawData', type: 'string' }
      ]
    }
  }
}

// App1_Inbound_DB_CL table (for DBA team)
resource app1InboundDBTable 'Microsoft.OperationalInsights/workspaces/tables@2022-10-01' = {
  parent: workspace
  name: 'App1_Inbound_DB_CL'
  properties: {
    schema: {
      name: 'App1_Inbound_DB_CL'
      columns: [
        // Same schema as above
      ]
    }
  }
}

// DCR with domain-based routing
resource app1InboundAPIDCR 'Microsoft.Insights/dataCollectionRules@2023-03-11' = {
  name: 'dcr-app1-inbound-api'
  location: location
  properties: {
    dataCollectionEndpointId: dce.id
    streamDeclarations: {
      'Custom-App1Logs': {
        columns: [/* same as table */]
      }
    }
    destinations: {
      logAnalytics: [{ workspaceResourceId: workspace.id, name: 'workspace' }]
    }
    dataFlows: [{
      streams: ['Custom-App1Logs']
      destinations: ['workspace']
      transformKql: @'source
| where Fqdn == "api.example.com" and TrafficType == "Inbound"
'@
      outputStream: 'Custom-App1_Inbound_API_CL'
    }]
  }
}
```

### RBAC Setup

```bash
# Grant API team read access to API table
az role assignment create \
  --assignee <API_TEAM_GROUP_ID> \
  --role "Log Analytics Reader" \
  --scope "/subscriptions/<SUB>/resourceGroups/<RG>/providers/Microsoft.OperationalInsights/workspaces/<WORKSPACE>/tables/App1_Inbound_API_CL"

# Grant DBA team read access to DB table
az role assignment create \
  --assignee <DBA_TEAM_GROUP_ID> \
  --role "Log Analytics Reader" \
  --scope "/subscriptions/<SUB>/resourceGroups/<RG>/providers/Microsoft.OperationalInsights/workspaces/<WORKSPACE>/tables/App1_Inbound_DB_CL"
```

### Testing Domain-Split Tables

```bash
# Send domain-specific traffic
curl "https://$APP1/firewall/inbound/domain/api.example.com?count=20"
curl "https://$APP1/firewall/inbound/domain/db.internal.com?count=15"

# Wait 2-3 minutes
```

```kql
// API team sees only API logs
App1_Inbound_API_CL
| count
// Result: ~20

// DBA team sees only DB logs
App1_Inbound_DB_CL
| count
// Result: ~15
```

---

## Troubleshooting

### Logs not appearing?

**Check ingestion delay:**
- Wait 2-5 minutes after generating logs
- Check app health: `curl https://$APP1/`

**Verify app configuration:**
```bash
# Check app is running
az webapp show --name app1-dcr-demo-<id> --resource-group rg-dcr-demo --query state
# Should return "Running"

# Check environment variables
az webapp config appsettings list \
  --name app1-dcr-demo-<id> \
  --resource-group rg-dcr-demo \
  --query "[?name=='DCE_ENDPOINT'].value"
```

### Wrong number of logs?

**Domain-specific logs not matching count:**
- Check domain spelling: `api.example.com` (no typos)
- Verify app name: App1 uses different domains than App2
- Check TrafficType field: `where TrafficType == "Inbound"`

**Example verification:**
```bash
# Send exactly 15 logs
curl "https://$APP1/firewall/inbound/domain/api.example.com?count=15"

# Wait 3 minutes, then query
```

```kql
App1Logs_CL
| where Fqdn == "api.example.com" 
  and TimeGenerated > ago(5m)
| count
// Should be ~15
```

### Threat indicators not showing?

Threats are generated randomly:
- Denied logs have ~30% chance of threat indicator
- Port scans always have "SuspiciousScanning"
- Use `/firewall/threat` endpoint for guaranteed high-risk port

### Domain-based filtering not working?

**If using single table:**
- This is expected behavior - all logs go to one table
- Use KQL to filter: `where Fqdn == "api.example.com"`
- For true isolation, create domain-specific tables (see Advanced section)

**If using domain-specific tables:**
- Check DCR transformKql includes domain filter
- Verify table names match: `App1_Inbound_API_CL` (exact case)
- Check DCR dataFlows outputStream matches table name

### Performance issues?

**Generating too many logs:**
- Limit to 50 logs per request (enforced in code)
- Space out large batches (wait 30s between requests)

**Query timeout:**
- Add time filter: `where TimeGenerated > ago(1h)`
- Limit results: `| take 100`

---

## Summary

**Quick Commands:**
```bash
# Outbound traffic
curl "https://$APP1/firewall/logs/10"
curl "https://$APP1/firewall/threat"
curl "https://$APP1/firewall/portscan"

# Inbound traffic
curl "https://$APP1/firewall/inbound/logs/10"
curl "https://$APP1/firewall/inbound/domain/api.example.com?count=15"
curl "https://$APP1/firewall/inbound/scenario"

# Verification
App1Logs_CL | where TimeGenerated > ago(10m) | count
```

**Key Files:**
- `app/firewall-logs.js` - Log generation library
- `app/server.js` - Endpoints
- `main.bicep` - Infrastructure (optional enhancements)
- `FIREWALL_QUICK_REF.md` - Quick copy/paste commands

**Next Steps:**
1. Test basic endpoints
2. Try domain-based filtering: `/firewall/inbound/domain/:domain`
3. Verify with KQL queries
4. (Optional) Create domain-specific tables for true RBAC
