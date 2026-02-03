# transformKql quick guide

## What `transformKql` does
`transformKql` lets a Data Collection Rule (DCR) filter, reshape, or enrich data **before** it is written to a Log Analytics table. The special value `source` means “pass through unchanged.”

## Typical uses
- **Filter**: keep only the events you care about
- **Split**: route different subsets to different tables using multiple DCRs
- **Parse**: extract fields from JSON or text
- **Enrich**: add computed columns

## Filtering by source IP or domain
Use standard KQL predicates inside `transformKql`.

**Source IP (exact):**
```kql
source
| where SourceIP == "203.0.113.10"
```

**Source IP (list):**
```kql
source
| where SourceIP in ("203.0.113.10", "198.51.100.27")
```

**Public IPs only:**
```kql
source
| where ipv4_is_private(SourceIP) == false
```

**Domain / FQDN:**
```kql
source
| where Fqdn == "example.com"
```

```kql
source
| where Fqdn endswith ".corp.example.com"
```

## Firewall log splitting example (concept)
Azure Firewall emits multiple categories of logs. You can split them into separate tables by creating multiple DCRs with different `transformKql` filters.

**Application rules table:**
```kql
source
| where OperationName == "AzureFirewallApplicationRule"
```

**Network rules table:**
```kql
source
| where OperationName == "AzureFirewallNetworkRule"
```

**Threat intel table:**
```kql
source
| where OperationName == "AzureFirewallThreatIntelLog"
```

Each DCR routes its filtered data to a different custom table (for example, `FirewallAppRules_CL`, `FirewallNetRules_CL`, `FirewallThreats_CL`).

## More Examples

### Example 1: Parse JSON Logs
Extract nested fields from JSON-formatted log data:

```kql
source
| extend ParsedData = parse_json(RawData)
| extend 
    UserId = tostring(ParsedData.user.id),
    UserName = tostring(ParsedData.user.name),
    Action = tostring(ParsedData.action),
    ResourceType = tostring(ParsedData.resource.type),
    Status = tostring(ParsedData.status)
| project TimeGenerated, UserId, UserName, Action, ResourceType, Status
```

### Example 2: Filter by Severity + Enrich with Risk Score
Keep only errors and critical events, add computed risk level:

```kql
source
| where Level in ("Error", "Critical")
| extend RiskScore = case(
    Level == "Critical", 5,
    Level == "Error", 4,
    2
)
| extend IsBusinessHours = hourofday(TimeGenerated) between (9 .. 17)
| extend DayName = dayname(TimeGenerated)
| project TimeGenerated, Message, Level, RiskScore, IsBusinessHours, DayName
```

### Example 3: Extract Fields from Text (HTTP Logs)
Parse unstructured HTTP log lines:

```kql
source
| extend 
    StatusCode = extract(@"HTTP/\d\.\d"" (\d{3})", 1, Message),
    ResponseTime = extract(@"(\d+)ms", 1, Message),
    Endpoint = extract(@"(GET|POST|PUT|DELETE) ([^\s]+)", 2, Message),
    UserAgent = extract(@"User-Agent: ([^\s]+)", 1, Message)
| extend 
    StatusCodeInt = toint(StatusCode),
    ResponseTimeInt = toint(ResponseTime),
    IsSlowResponse = ResponseTimeInt > 1000,
    IsError = StatusCodeInt >= 400
| project TimeGenerated, Endpoint, StatusCodeInt, ResponseTimeInt, IsSlowResponse, IsError, UserAgent
```

### Example 4: Reduce Log Volume - Keep Only Errors + Sample Info Logs
Filter out noise while keeping representative sample:

```kql
source
| where Level == "Error" 
    or (Level == "Info" and rand() < 0.1)  // Keep only 10% of Info logs
    or Level == "Warning"                   // Keep all warnings
| project TimeGenerated, Level, Message, AppName
```

### Example 5: Firewall - Split Denied vs Allowed Traffic
Two separate DCRs for different outcomes:

**DCR for Allowed Traffic:**
```kql
source
| where Action == "Allow" or Action == "Allowed"
| extend 
    Hour = hourofday(TimeGenerated),
    DayOfWeek = dayofweek(TimeGenerated),
    ThroughputCategory = case(
        tolong(BytesSent) > 1000000, "HighVolume",
        tolong(BytesSent) > 100000, "MediumVolume",
        "LowVolume"
    )
| project TimeGenerated, SourceIP, DestinationIP, DestinationPort, Protocol, ThroughputCategory
```

**DCR for Denied Traffic (Security Focus):**
```kql
source
| where Action == "Deny" or Action == "Denied"
| extend 
    RiskScore = case(
        DestinationPort in (22, 3389, 1433, 3306), 5,  // SSH, RDP, SQL, MySQL
        DestinationPort < 1024, 3,                       // System ports
        2                                                 // Default
    ),
    IsFromInternet = not(ipv4_is_private(SourceIP)),
    IsSuspiciousPort = DestinationPort in (4444, 5555, 8888, 9999, 666)
| project TimeGenerated, SourceIP, DestinationIP, DestinationPort, Protocol, RiskScore, IsFromInternet, IsSuspiciousPort
```

### Example 6: Azure Firewall - Application Rules with Parsing
Extract FQDN and application details:

```kql
source
| where OperationName == "AzureFirewallApplicationRule"
| extend 
    ParsedMsg = parse_json(msg_s),
    Fqdn = extract(@"Destination FQDN: ([^\s]+)", 1, msg_s),
    SourceIP = tostring(ParsedMsg.SourceIp),
    Protocol = tostring(ParsedMsg.Protocol),
    Action = tostring(ParsedMsg.Action)
| where Action == "Deny"  // Only interested in denials
| extend 
    IsInternalIP = ipv4_is_private(SourceIP),
    DomainCategory = case(
        Fqdn contains "microsoft", "Microsoft",
        Fqdn contains "google", "Google",
        Fqdn contains "amazon", "AWS",
        "Other"
    )
| project TimeGenerated, SourceIP, Fqdn, Protocol, DomainCategory, IsInternalIP
```

### Example 7: Application Logs - Filter by Level + Add Correlation ID
Enrich with computed identifiers for tracing:

```kql
source
| where Level in ("Error", "Warning", "Critical")
| extend 
    CorrelationId = extract(@"correlation[_:]?id[=:]([a-zA-Z0-9\-]+)", 1, RawData),
    RequestId = extract(@"request[_:]?id[=:]([a-zA-Z0-9\-]+)", 1, RawData),
    Module = extract(@"Module[=:]([a-zA-Z0-9\.]+)", 1, RawData)
| extend 
    HasCorrelationId = isnotempty(CorrelationId),
    HasRequestId = isnotempty(RequestId)
| project TimeGenerated, Level, Module, Message, CorrelationId, RequestId, HasCorrelationId, HasRequestId
```

### Example 8: Network Security Group (NSG) Logs - Split by Direction and Action
Separate inbound/outbound and allow/deny:

```kql
source
| where Direction == "I" and Action == "D"  // Inbound Denies only
| extend 
    SuspiciousPort = DestinationPort in (22, 3389, 445, 135, 139, 3306, 1433),
    SourceLocation = extract(@"SourceLocation: ([A-Z]+)", 1, Message),
    Protocol_Name = case(
        Protocol == "T", "TCP",
        Protocol == "U", "UDP",
        Protocol
    )
| where SuspiciousPort == true
| project TimeGenerated, SourceIP, DestinationIP, DestinationPort, Protocol_Name, SourceLocation
```

### Example 9: Filter High-Value Events Only
Keep only events with specific attributes to reduce storage:

```kql
source
| where (Level == "Critical") 
    or (Level == "Error" and Message contains any ("failed", "exception", "timeout"))
    or (Level == "Warning" and AppName in ("PaymentService", "AuthService", "ApiGateway"))
| extend 
    Priority = case(
        Level == "Critical", 1,
        Level == "Error", 2,
        3
    )
| project TimeGenerated, AppName, Level, Message, Priority
```

### Example 10: Extract and Validate IP Addresses
Filter by IP validity and range:

```kql
source
| where isnotempty(SourceIP)
| extend 
    SourceIPOctet1 = toint(extract(@"^(\d+)", 1, SourceIP)),
    IsPrivateIP = ipv4_is_private(SourceIP),
    IsValidIP = ipv4_is_valid(SourceIP)
| where IsValidIP == true
| where SourceIPOctet1 != 127  // Exclude localhost range
| project TimeGenerated, SourceIP, IsPrivateIP, Message
```

### Example 11: Firewall - Detect Scanning Behavior
Flag sources hitting many ports (potential port scan):

```kql
source
| where OperationName == "AzureFirewallNetworkRule"
| extend SourceIP = tostring(SourceIp)
| where Action == "Deny"
| summarize 
    UniquePortsHit = dcount(DestinationPort),
    DenyCount = count(),
    TimeSpan = max(TimeGenerated) - min(TimeGenerated)
    by SourceIP
| where UniquePortsHit > 10  // Hit more than 10 ports = suspicious
| extend 
    RiskLevel = case(
        UniquePortsHit > 50, "Critical",
        UniquePortsHit > 25, "High",
        "Medium"
    )
| project SourceIP, UniquePortsHit, DenyCount, TimeSpan, RiskLevel
```

### Example 12: Multi-Condition Filter for Compliance
Keep only logs matching multiple criteria:

```kql
source
| where TimeGenerated > ago(1h)  // Last hour only
| where AppName in ("PaymentService", "BillingService")  // Sensitive services
| where Level in ("Error", "Critical", "Warning")
| where (Message contains "exception" or Message contains "failed" or Message contains "denied")
| extend 
    IsCompliance = true,
    AlertTime = TimeGenerated,
    SeverityCode = case(
        Level == "Critical", "SEV1",
        Level == "Error", "SEV2",
        "SEV3"
    )
| project TimeGenerated, AppName, Level, SeverityCode, Message
```

## Notes and limitations
- `transformKql` runs **at ingestion time**. Keep it simple for performance.
- Complex analytics should be done later in queries, not in transform.
- If data doesn’t match the stream schema, ingestion fails.

## Summary
Use `transformKql` to filter and shape data at the point of ingestion. For firewall logs, create multiple DCRs, each filtering a specific `OperationName`, and route each to its own table.

---

## Architecture Pattern: Single Firewall → Multiple Apps → Separate Tables

When you have **one firewall, many apps, and high data volume**, use a multi-dimensional DCR strategy to route relevant logs to specific tables for different teams.

### Recommended Approach

**Split on three dimensions:**

1. **Application** (source IP or FQDN) - which app/business unit
2. **Action** (allow vs deny) - what happened
3. **Risk Level** (port, threat type) - severity for alerting

### Visual Architecture

```
Azure Firewall (all logs)
    ↓ Data Collection Endpoint
    ├─→ DCR-App1-Denied → App1Denied_CL (app team, security)
    ├─→ DCR-App1-Allowed → App1Allowed_CL (ops team)
    ├─→ DCR-App2-Denied → App2Denied_CL (app team, security)
    ├─→ DCR-App2-Allowed → App2Allowed_CL (ops team)
    ├─→ DCR-Threats → FirewallThreats_CL (SOC team)
    └─→ DCR-SuspiciousPorts → SuspiciousActivity_CL (security team)
```

### Sizing Guide

**Small (1-3 apps):** 1 DCR per app → 3 tables
```
App1 → App1Logs_CL
App2 → App2Logs_CL
App3 → App3Logs_CL
```

**Medium (4-10 apps):** 1 "allow" + 1 "deny" per app → 8-20 tables (**RECOMMENDED**)
```
App1 Denied → App1Denied_CL (security focused)
App1 Allowed → App1Allowed_CL (app team focused)
App2 Denied → App2Denied_CL
App2 Allowed → App2Allowed_CL
... (repeat for each app)
Threats → FirewallThreats_CL (all teams)
```

**Large (10+ apps):** Group by business unit, not individual app
```
E-commerce Unit → EcomDenied_CL, EcomAllowed_CL
Finance Unit → FinanceDenied_CL, FinanceAllowed_CL
Operations Unit → OpsDenied_CL, OpsAllowed_CL
... (reduces total table count, use queries to slice further)
```

### DCR Filter Examples by App

**App1 Denied Traffic:**
```kql
source
| where SourceIP in ("10.1.0.0/24", "203.0.113.10")
| where Action == "Deny"
| extend RiskScore = case(
    DestinationPort in (22, 3389, 445), 5,  // High-risk ports
    DestinationPort < 1024, 3,               // System ports
    1
  )
| project TimeGenerated, SourceIP, DestinationIP, DestinationPort, Protocol, Action, RiskScore
```

**App2 Allowed Traffic (Sampled to reduce volume):**
```kql
source
| where SourceIP in ("10.2.0.0/24", "203.0.113.11")
| where Action == "Allow"
| where rand() < 0.1  // Keep 10% for cost control
| project TimeGenerated, SourceIP, DestinationIP, DestinationPort, Protocol, BytesSent, BytesReceived
```

**Threats & Anomalies (All sources):**
```kql
source
| where Message contains any ("ThreatIntel", "Malware", "Phishing")
    or DestinationPort in (22, 3389, 445, 1433, 3306)
    or Message contains "port scan"
| extend 
    ThreatLevel = case(
      Message contains "Malware", "Critical",
      Message contains "ThreatIntel", "High",
      "Medium"
    )
| project TimeGenerated, SourceIP, DestinationIP, Message, ThreatLevel
```

### Bicep Implementation Pattern

```bicep
// Define apps as parameter
param apps array = [
  { name: 'app1', sourceIps: ['10.1.0.0/24', '203.0.113.10'] }
  { name: 'app2', sourceIps: ['10.2.0.0/24', '203.0.113.11'] }
  { name: 'app3', sourceIps: ['10.3.0.0/24', '203.0.113.12'] }
  { name: 'app4', sourceIps: ['10.4.0.0/24', '203.0.113.13'] }
]

// Loop to create tables for each app (2 tables per app)
@batchSize(2)
resource appTables 'Microsoft.OperationalInsights/workspaces/tables@2022-10-01' = [for (app, i) in apps: {
  parent: workspace
  name: '${app.name}Denied_CL'
  properties: {
    schema: {
      name: '${app.name}Denied_CL'
      columns: [
        { name: 'TimeGenerated', type: 'datetime' }
        { name: 'SourceIP', type: 'string' }
        { name: 'DestinationIP', type: 'string' }
        { name: 'DestinationPort', type: 'int' }
        { name: 'Protocol', type: 'string' }
        { name: 'Action', type: 'string' }
        { name: 'RiskScore', type: 'int' }
      ]
    }
  }
}]

// Loop to create DCRs for each app's denied traffic
resource dcrsAppDenied 'Microsoft.Insights/dataCollectionRules@2022-06-01' = [for (app, i) in apps: {
  name: 'dcr-${app.name}-denied'
  location: location
  properties: {
    dataCollectionEndpointId: dataCollectionEndpoint.id
    streamDeclarations: {
      'Custom-FirewallLogs': {
        columns: [
          { name: 'TimeGenerated', type: 'datetime' }
          { name: 'SourceIP', type: 'string' }
          { name: 'DestinationIP', type: 'string' }
          { name: 'DestinationPort', type: 'int' }
          { name: 'Protocol', type: 'string' }
          { name: 'Action', type: 'string' }
          { name: 'Message', type: 'string' }
        ]
      }
    }
    destinations: {
      logAnalytics: [{ workspaceResourceId: workspace.id, name: 'workspace' }]
    }
    dataFlows: [
      {
        streams: ['Custom-FirewallLogs']
        destinations: ['workspace']
        transformKql: '''
          source
          | where SourceIP in (${join('"', app.sourceIps, '"')})
          | where Action == "Deny"
          | extend RiskScore = case(
              DestinationPort in (22, 3389, 445, 1433, 3306), 5,
              DestinationPort < 1024, 3,
              1
            )
          | project TimeGenerated, SourceIP, DestinationIP, DestinationPort, Protocol, Action, RiskScore
        '''
        outputStream: 'Custom-${app.name}Denied_CL'
      }
    ]
  }
  dependsOn: [appTables[i]]
}]

// Loop to create role assignments (each app team sees only their table)
resource appTeamRoles 'Microsoft.Authorization/roleAssignments@2022-04-01' = [for (app, i) in apps: {
  scope: dcrsAppDenied[i]
  name: guid(dcrsAppDenied[i].id, app.name)
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '3913510d-42f4-4e42-8a64-420c390055eb')
    principalId: app.teamGroupId  // Pass as parameter
    principalType: 'Group'
  }
}]
```

### Storage Optimization

**Filter Early - Save 70% Storage:**
```kql
// Don't store low-risk allowed traffic
source
| where Action == "Deny"  // Keep all denies
    or DestinationPort in (443, 80, 3306, 5432)  // Only critical ports for allows
    or Message contains "ThreatIntel"
```

**Sample High-Volume Flows:**
```kql
source
| where Action == "Allow"
| where rand() < 0.1  // Keep only 10%
| project TimeGenerated, SourceIP, DestinationIP, DestinationPort
```

**Aggregate Instead of Raw Logs (if full audit not required):**
```kql
source
| where Action == "Allow"
| summarize 
    FlowCount = count(),
    BytesSent = sum(tolong(SentBytes)),
    BytesReceived = sum(tolong(ReceivedBytes))
    by bin(TimeGenerated, 5m), SourceIP, DestinationIP, DestinationPort, Protocol
| project TimeGenerated, SourceIP, DestinationIP, DestinationPort, Protocol, FlowCount, BytesSent, BytesReceived
```

### RBAC Strategy

**By Team & Table:**

| Team | Can Read | Purpose |
|------|----------|---------|
| App1 Team | App1Denied_CL, App1Allowed_CL | Monitor their app's traffic |
| App2 Team | App2Denied_CL, App2Allowed_CL | Monitor their app's traffic |
| Security Team | All *Denied_CL, FirewallThreats_CL | Review denies + threats |
| SOC | FirewallThreats_CL, SuspiciousActivity_CL | Incident response |
| Compliance | FirewallAudit_CL | Full audit trail |
| Operations | All Allowed tables | Performance monitoring |

**Bicep Implementation:**
```bicep
// Security team sees all denies
resource securityTeamRoleAllApps 'Microsoft.Authorization/roleAssignments@2022-04-01' = [for (app, i) in apps: {
  scope: dcrsAppDenied[i]
  name: guid(dcrsAppDenied[i].id, 'SecurityTeam')
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '3913510d-42f4-4e42-8a64-420c390055eb')
    principalId: securityGroupId
    principalType: 'Group'
  }
}]
```

### Query Examples by Team

**App Team - High-Risk Denies:**
```kql
App1Denied_CL
| where TimeGenerated > ago(7d)
| where RiskScore >= 3
| summarize Count = count() by DestinationPort, Protocol
| sort by Count desc
```

**Security Team - Port Scan Detection:**
```kql
union App1Denied_CL, App2Denied_CL, App3Denied_CL, App4Denied_CL
| where TimeGenerated > ago(1h)
| summarize UniquePortsHit = dcount(DestinationPort) by SourceIP
| where UniquePortsHit > 20
| project SourceIP, UniquePortsHit
```

**Compliance - Monthly Audit:**
```kql
union App1Allowed_CL, App1Denied_CL, App2Allowed_CL, App2Denied_CL
| where TimeGenerated between (startofmonth(now()) .. endofmonth(now()))
| summarize 
    AllowCount = countif(Action == "Allow"),
    DenyCount = countif(Action == "Deny"),
    TotalBytes = sum(tolong(BytesSent))
    by bin(TimeGenerated, 1d), SourceIP
```

**Operations - Throughput Monitoring:**
```kql
union App1Allowed_CL, App2Allowed_CL, App3Allowed_CL, App4Allowed_CL
| where TimeGenerated > ago(24h)
| summarize 
    TotalFlows = count(),
    TotalGBytes = sum(tolong(BytesSent)) / 1024 / 1024 / 1024
    by bin(TimeGenerated, 1h), SourceIP
| sort by TimeGenerated desc
```

### Key Takeaways

✅ **Create 1 DCR per (app + action) combination**
- Easier RBAC enforcement
- Teams see only their data
- Faster queries (smaller tables)

✅ **Use `transformKql` to filter at ingestion**
- Reduces storage by 70%
- Better performance
- Data quality enforcement

✅ **Use Bicep loops for scale**
- Define apps in parameter array
- Generate DCRs programmatically
- Easy to add/remove apps

✅ **Combine RBAC at DCR level with query-time filtering**
- DCR RBAC controls table access
- Queries further slice by time, severity, etc.

✅ **Separate "deny" and "allow" traffic**
- Security team focuses on denies (small table, fast queries)
- App teams get their allowed traffic (for debugging)
- Compliance keeps audit of all (archival storage)
