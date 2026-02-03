# Firewall DCR Testing - Quick Reference

## Architecture Update

The system now uses **separate tables for basic and firewall logs**:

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

## What's New

Your app now generates **firewall-style logs** to test DCR filtering!

## Files Added

1. **app/firewall-logs.js** - Log generation library
2. **FIREWALL_TESTING_GUIDE.md** - Complete testing guide

## New Endpoints

```
OUTBOUND TRAFFIC (App initiating connections):
/firewall/log                    Single firewall log (random action)
/firewall/logs/:count            Multiple logs (e.g., /firewall/logs/10)
/firewall/logs/:count?action=X   Specific action (Allow/Deny/Mixed)
/firewall/threat                 High-risk port attempt (RDP/SSH/SQL)
/firewall/portscan               Port scanning simulation
/firewall/demo                   Complete demo scenario

INBOUND TRAFFIC (External connections to app) - NEW:
/firewall/inbound/log                       Single inbound log
/firewall/inbound/logs/:count               Multiple inbound logs
/firewall/inbound/logs/:count?action=X      Inbound with specific action
/firewall/inbound/domain/:domain            Domain-specific logs (FILTERING TEST)
/firewall/inbound/scenario                  Realistic mix: API, DB, cache
```

## Quick Commands

### Generate Test Data
```bash
APP1="app1-dcr-demo-<id>.azurewebsites.net"
APP2="app2-dcr-demo-<id>.azurewebsites.net"

# ===== OUTBOUND TRAFFIC =====
# Single log
curl "https://$APP1/firewall/log"

# 10 allowed logs
curl "https://$APP1/firewall/logs/10?action=Allow"

# 5 denied logs
curl "https://$APP1/firewall/logs/5?action=Deny"

# Threat/high-risk
curl "https://$APP1/firewall/threat"

# Port scanning
curl "https://$APP1/firewall/portscan"

# Full demo
curl "https://$APP1/firewall/demo" && curl "https://$APP2/firewall/demo"

# ===== INBOUND TRAFFIC (NEW - Domain-based filtering) =====
# Single inbound log (random domain)
curl "https://$APP1/firewall/inbound/log"

# 10 inbound logs (mixed actions)
curl "https://$APP1/firewall/inbound/logs/10"

# 15 logs to api.example.com (perfect for testing domain filtering)
curl "https://$APP1/firewall/inbound/domain/api.example.com?count=15"

# 8 logs to db.internal.com
curl "https://$APP1/firewall/inbound/domain/db.internal.com?count=8"

# Realistic scenario (API + DB + cache + threats)
curl "https://$APP1/firewall/inbound/scenario"
```

## What Gets Logged

Each firewall log includes:
```json
{
  "TimeGenerated": "2026-02-03T10:30:00Z",
  "SourceIP": "10.1.0.10",        // App-specific (10.1.x for App1, 10.2.x for App2)
  "DestinationIP": "203.0.113.42",
  "DestinationPort": 443,         // Mix of normal and high-risk
  "Protocol": "TCP",
  "Action": "Allow",              // or "Deny"
  "Fqdn": "api.example.com",
  "ThreatIndicator": null,        // or "SuspiciousScanning", "ThreatIntel-Match"
  "BytesSent": 45230,
  "BytesReceived": 123456,
  "AppName": "App1",
  "Message": "Allow TCP from 10.1.0.10 to 203.0.113.42:443 (api.example.com)"
}
```

## Verify in Log Analytics

Wait 2-5 minutes after generating logs, then query:

```kql
// See all firewall logs
App1Logs_CL
| where TimeGenerated > ago(10m)
| project TimeGenerated, SourceIP, DestinationPort, Action, Fqdn

// Check IP ranges
App1Logs_CL | distinct SourceIP  // Should show 10.1.0.x
App2Logs_CL | distinct SourceIP  // Should show 10.2.0.x

// Count allows vs denies
App1Logs_CL | summarize by Action

// Find high-risk ports
App1Logs_CL | where DestinationPort in (22, 445, 1433, 3306, 3389)

// Port scan detection
App1Logs_CL | summarize Ports = dcount(DestinationPort) by SourceIP | where Ports > 5
```

## Testing Checklist

- [ ] Deploy updated app: `./deploy.sh`
- [ ] Generate logs: `curl "https://$APP1/firewall/demo"`
- [ ] Wait 2-5 minutes for ingestion
- [ ] Query in Log Analytics: `App1Logs_CL | take 10`
- [ ] Verify App1 has 10.1.x IPs, App2 has 10.2.x IPs
- [ ] Check mixed Action values (Allow/Deny)
- [ ] Verify high-risk ports present
- [ ] Generate `/firewall/portscan` and verify multiple ports from same IP

## Advanced: Add DCR Filtering (Optional)

To fully test the DCR splitting concept:

1. Add new tables to `main.bicep`:
   - App1Denied_CL, App1Allowed_CL
   - App2Denied_CL, App2Allowed_CL

2. Add DCRs with transformKql:
   ```bicep
   transformKql: '''
     source
     | where AppName == "App1" and Action == "Deny"
   '''
   ```

3. Test:
   ```bash
   curl "https://$APP1/firewall/logs/50?action=Deny"
   # Verify all 50 logs appear ONLY in App1Denied_CL
   ```

## Key Features

✅ **App-Specific IP Ranges**
- App1: 10.1.0.10, 10.1.0.11, 10.1.0.12
- App2: 10.2.0.20, 10.2.0.21, 10.2.0.22

✅ **Action Splitting**
- Allow (~70%), Deny (~30%)
- Test with `?action=Allow|Deny|Mixed`

✅ **Risk-Based Ports**
- High-risk: 22, 445, 1433, 3306, 3389
- Normal: 80, 443, 5432, 8080, 6379

✅ **Threat Scenarios**
- Port scanning (9 unique ports)
- High-risk protocols
- Threat indicators

✅ **Volume Testing**
- Generate 1-1000+ logs instantly
- Test DCR performance
- Load testing ready

## Example: Complete Test Flow

```bash
# 1. Deploy
./deploy.sh
# Wait 10-15 minutes

# 2. Generate mixed scenario
curl "https://app1-dcr-demo-<id>.azurewebsites.net/firewall/demo"
curl "https://app2-dcr-demo-<id>.azurewebsites.net/firewall/demo"

# 3. Generate threat patterns
curl "https://app1-dcr-demo-<id>.azurewebsites.net/firewall/portscan"
curl "https://app1-dcr-demo-<id>.azurewebsites.net/firewall/threat"

# 4. Test domain-based filtering (NEW)
curl "https://app1-dcr-demo-<id>.azurewebsites.net/firewall/inbound/domain/api.example.com?count=15"
curl "https://app1-dcr-demo-<id>.azurewebsites.net/firewall/inbound/domain/db.internal.com?count=10"
curl "https://app2-dcr-demo-<id>.azurewebsites.net/firewall/inbound/scenario"

# 5. Wait for ingestion (2-5 minutes)
sleep 120

# 6. Verify in Log Analytics Portal
# Run queries from "Verify in Log Analytics" section above
```

## Domain-Based Filtering (NEW)

Test role-based log access by domain:

```kql
// All inbound logs for App1 by domain
App1Logs_CL
| where TrafficType == "Inbound"
| summarize Count = count() by Fqdn

// Only API traffic
App1Logs_CL
| where Fqdn == "api.example.com" and TrafficType == "Inbound"

// Denied inbound to DB
App1Logs_CL
| where Fqdn == "db.internal.com" and Action == "Deny"
```

**Advanced**: Implement role-based access by creating separate tables per domain:
- `App1_Inbound_API_CL` → API team access
- `App1_Inbound_DB_CL` → DBA access
- `App1_Inbound_Cache_CL` → Ops access

See **FIREWALL_TESTING_GUIDE.md** for complete guide.

---

## Documentation

- **FIREWALL_TESTING_GUIDE.md** - Complete testing guide with all scenarios
- **transformKQL.md** - DCR filtering concepts and examples

## Troubleshooting

**Logs not appearing?**
- Check app health: `curl https://$APP1/`
- Should see: `"azureMonitorConfigured":true`
- Wait full 2-5 minutes for ingestion
- Check app logs: `az webapp log tail -g rg-dcr-demo -n app1-dcr-demo-<id>`

**Endpoints not found?**
- Ensure app redeployed: Check last deployment time
- Redeploy if needed: `./deploy.sh`

**IP ranges wrong?**
- App1 should always show 10.1.x.x, App2 should show 10.2.x.x
- Check `app/firewall-logs.js` APP_CONFIGS for ranges

## Next Steps

1. **Test & Verify** - Follow quick commands above
2. **Read Full Guides** - See FIREWALL_TESTING_GUIDE.md
3. **Add Advanced DCRs** - Split by action/app/risk
4. **Production Pattern** - Apply multi-app architecture from transformKQL.md

Happy testing! 🔥
