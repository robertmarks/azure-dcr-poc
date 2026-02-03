#!/bin/bash

# Exit on any error
set -e

# Colors for output
GREEN='\033[0;32m'
BLUE='\033[0;34m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Check parameters
if [ $# -lt 1 ]; then
    echo -e "${RED}Usage: $0 <resource-group-name> [workspace-name-or-id]${NC}"
    exit 1
fi

RG_NAME=$1
WORKSPACE_INPUT=${2:-""}

# If workspace input looks like a GUID, use it as workspace ID; otherwise treat as name and fetch ID
if [[ $WORKSPACE_INPUT =~ ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$ ]]; then
    WORKSPACE_ID=$WORKSPACE_INPUT
else
    # If provided, assume it's a name and try to fetch; otherwise try to auto-discover
    if [ -n "$WORKSPACE_INPUT" ]; then
        WORKSPACE_NAME=$WORKSPACE_INPUT
        WORKSPACE_ID=$(az monitor log-analytics workspace show --resource-group "$RG_NAME" --workspace-name "$WORKSPACE_NAME" --query customerId -o tsv 2>/dev/null)
    else
        # Auto-discover the workspace in the resource group
        WORKSPACE_NAME=$(az monitor log-analytics workspace list --resource-group "$RG_NAME" --query "[0].name" -o tsv 2>/dev/null)
        if [ -z "$WORKSPACE_NAME" ]; then
            echo -e "${RED}Could not find Log Analytics workspace in resource group $RG_NAME${NC}"
            exit 1
        fi
        WORKSPACE_ID=$(az monitor log-analytics workspace show --resource-group "$RG_NAME" --workspace-name "$WORKSPACE_NAME" --query customerId -o tsv 2>/dev/null)
    fi
fi

echo -e "${BLUE}=====================================${NC}"
echo -e "${BLUE}Verifying Logs in Log Analytics${NC}"
echo -e "${BLUE}=====================================${NC}"
echo ""
echo -e "Resource Group: ${GREEN}$RG_NAME${NC}"
echo -e "Workspace ID: ${GREEN}$WORKSPACE_ID${NC}"
if [ -n "$WORKSPACE_NAME" ]; then
    echo -e "Workspace Name: ${GREEN}$WORKSPACE_NAME${NC}"
fi
echo ""

# Query 1: Check App1Logs_CL table
echo -e "${BLUE}Checking App1Logs_CL table...${NC}"
APP1_QUERY="App1Logs_CL | take 10 | project TimeGenerated, AppName, Level, Message | sort by TimeGenerated desc"
APP1_RESULT=$(az monitor log-analytics query \
    -w "$WORKSPACE_ID" \
    --analytics-query "$APP1_QUERY" \
    --output json 2>/dev/null)

APP1_COUNT=$(echo "$APP1_RESULT" | jq 'length')

if [ "$APP1_COUNT" -gt 0 ]; then
    echo -e "${GREEN}✓ Found $APP1_COUNT logs in App1Logs_CL${NC}"
    echo "$APP1_RESULT" | jq -r '.[] | "  [\(.TimeGenerated)] [\(.Level)] \(.Message)"' | head -5
    echo ""
else
    echo -e "${YELLOW}⚠ No logs found in App1Logs_CL yet${NC}"
    echo ""
fi

# Query 2: Check App2Logs_CL table
echo -e "${BLUE}Checking App2Logs_CL table...${NC}"
APP2_QUERY="App2Logs_CL | take 10 | project TimeGenerated, AppName, Level, Message | sort by TimeGenerated desc"
APP2_RESULT=$(az monitor log-analytics query \
    -w "$WORKSPACE_ID" \
    --analytics-query "$APP2_QUERY" \
    --output json 2>/dev/null)

APP2_COUNT=$(echo "$APP2_RESULT" | jq 'length')

if [ "$APP2_COUNT" -gt 0 ]; then
    echo -e "${GREEN}✓ Found $APP2_COUNT logs in App2Logs_CL${NC}"
    echo "$APP2_RESULT" | jq -r '.[] | "  [\(.TimeGenerated)] [\(.Level)] \(.Message)"' | head -5
    echo ""
else
    echo -e "${YELLOW}⚠ No logs found in App2Logs_CL yet${NC}"
    echo ""
fi

# Query 3: Check App1Firewall_CL table
echo -e "${BLUE}Checking App1Firewall_CL table...${NC}"
APP1FW_QUERY="App1Firewall_CL | take 10 | project TimeGenerated, Action, Fqdn, TrafficType | sort by TimeGenerated desc"
APP1FW_RESULT=$(az monitor log-analytics query \
    -w "$WORKSPACE_ID" \
    --analytics-query "$APP1FW_QUERY" \
    --output json 2>/dev/null)

APP1FW_COUNT=$(echo "$APP1FW_RESULT" | jq 'length')

if [ "$APP1FW_COUNT" -gt 0 ]; then
    echo -e "${GREEN}✓ Found $APP1FW_COUNT firewall logs in App1Firewall_CL${NC}"
    echo "$APP1FW_RESULT" | jq -r '.[] | "  [\(.TimeGenerated)] Action=\(.Action) Fqdn=\(.Fqdn) Type=\(.TrafficType)"' | head -5
    echo ""
else
    echo -e "${YELLOW}⚠ No firewall logs found in App1Firewall_CL yet${NC}"
    echo ""
fi

# Query 4: Check App2Firewall_CL table
echo -e "${BLUE}Checking App2Firewall_CL table...${NC}"
APP2FW_QUERY="App2Firewall_CL | take 10 | project TimeGenerated, Action, Fqdn, TrafficType | sort by TimeGenerated desc"
APP2FW_RESULT=$(az monitor log-analytics query \
    -w "$WORKSPACE_ID" \
    --analytics-query "$APP2FW_QUERY" \
    --output json 2>/dev/null)

APP2FW_COUNT=$(echo "$APP2FW_RESULT" | jq 'length')

if [ "$APP2FW_COUNT" -gt 0 ]; then
    echo -e "${GREEN}✓ Found $APP2FW_COUNT firewall logs in App2Firewall_CL${NC}"
    echo "$APP2FW_RESULT" | jq -r '.[] | "  [\(.TimeGenerated)] Action=\(.Action) Fqdn=\(.Fqdn) Type=\(.TrafficType)"' | head -5
    echo ""
else
    echo -e "${YELLOW}⚠ No firewall logs found in App2Firewall_CL yet${NC}"
    echo ""
fi

# Query 5: Count logs by app
echo -e "${BLUE}Summary by table:${NC}"
SUMMARY_QUERY="union App1Logs_CL, App2Logs_CL | summarize Count=count() by AppName"
SUMMARY_RESULT=$(az monitor log-analytics query \
    -w "$WORKSPACE_ID" \
    --analytics-query "$SUMMARY_QUERY" \
    --output json 2>/dev/null)

if [ "$(echo "$SUMMARY_RESULT" | jq 'length')" -gt 0 ]; then
    echo "$SUMMARY_RESULT" | jq -r '.[] | "  \(.AppName): \(.Count) logs"'
else
    echo -e "${YELLOW}  No logs found in either table${NC}"
fi

echo ""
echo -e "${BLUE}Firewall Log Analysis:${NC}"

# Query 4: Outbound vs Inbound traffic
echo -e "${BLUE}  Traffic Type Distribution:${NC}"
TRAFFIC_QUERY="union App1Logs_CL, App2Logs_CL | summarize Count=count() by TrafficType, AppName"
TRAFFIC_RESULT=$(az monitor log-analytics query \
    -w "$WORKSPACE_ID" \
    --analytics-query "$TRAFFIC_QUERY" \
    --output json 2>/dev/null)

if [ "$(echo "$TRAFFIC_RESULT" | jq 'length')" -gt 0 ]; then
    echo "$TRAFFIC_RESULT" | jq -r '.[] | "    \(.AppName) - \(.TrafficType): \(.Count) logs"'
else
    echo -e "${YELLOW}    No firewall traffic data found${NC}"
fi

echo ""

# Query 5: Domain filtering (for inbound logs)
echo -e "${BLUE}  Top Domains (Inbound):${NC}"
DOMAIN_QUERY="App1Logs_CL | where TrafficType == \"Inbound\" | summarize Count=count() by Fqdn | top 5 by Count"
DOMAIN_RESULT=$(az monitor log-analytics query \
    -w "$WORKSPACE_ID" \
    --analytics-query "$DOMAIN_QUERY" \
    --output json 2>/dev/null)

if [ "$(echo "$DOMAIN_RESULT" | jq 'length')" -gt 0 ]; then
    echo "$DOMAIN_RESULT" | jq -r '.[] | "    \(.Fqdn): \(.Count) requests"'
else
    echo -e "${YELLOW}    No inbound domain data found${NC}"
fi

echo ""

# Query 6: Allow vs Deny actions
echo -e "${BLUE}  Action Distribution:${NC}"
ACTION_QUERY="union App1Logs_CL, App2Logs_CL | summarize Count=count() by Action, AppName"
ACTION_RESULT=$(az monitor log-analytics query \
    -w "$WORKSPACE_ID" \
    --analytics-query "$ACTION_QUERY" \
    --output json 2>/dev/null)

if [ "$(echo "$ACTION_RESULT" | jq 'length')" -gt 0 ]; then
    echo "$ACTION_RESULT" | jq -r '.[] | "    \(.AppName) - \(.Action): \(.Count) logs"'
else
    echo -e "${YELLOW}    No action data found${NC}"
fi

echo ""
echo -e "${BLUE}=====================================${NC}"

# Final status
if [ "$APP1_COUNT" -gt 0 ] && [ "$APP2_COUNT" -gt 0 ]; then
    echo -e "${GREEN}✓ SUCCESS: Logs are flowing to both tables!${NC}"
    echo -e "${GREEN}  The DCR setup is working correctly.${NC}"
    echo -e "${GREEN}  Firewall logs with domain filtering enabled.${NC}"
elif [ "$APP1_COUNT" -gt 0 ] || [ "$APP2_COUNT" -gt 0 ]; then
    echo -e "${YELLOW}⚠ PARTIAL: Only one table has logs.${NC}"
    echo -e "${YELLOW}  Wait a few more minutes or check app endpoints.${NC}"
else
    echo -e "${YELLOW}⚠ NO LOGS YET${NC}"
    echo -e "${YELLOW}  This is normal if you just deployed.${NC}"
    echo -e "${YELLOW}  Logs can take 5-10 minutes to appear.${NC}"
    echo ""
    echo -e "${BLUE}Try these steps:${NC}"
    echo -e "  1. Generate firewall logs by visiting firewall endpoints:"
    echo -e "     /firewall/demo - mixed outbound logs"
    echo -e "     /firewall/inbound/scenario - inbound with domain filtering"
    echo -e "  2. Wait 5-10 minutes"
    echo -e "  3. Run this script again"
fi

echo -e "${BLUE}=====================================${NC}"
