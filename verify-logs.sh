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
if [ $# -lt 2 ]; then
    echo -e "${RED}Usage: $0 <resource-group-name> <workspace-name>${NC}"
    exit 1
fi

RG_NAME=$1
WORKSPACE_NAME=$2

echo -e "${BLUE}=====================================${NC}"
echo -e "${BLUE}Verifying Logs in Log Analytics${NC}"
echo -e "${BLUE}=====================================${NC}"
echo ""
echo -e "Resource Group: ${GREEN}$RG_NAME${NC}"
echo -e "Workspace: ${GREEN}$WORKSPACE_NAME${NC}"
echo ""

# Query 1: Check App1Logs_CL table
echo -e "${BLUE}Checking App1Logs_CL table...${NC}"
APP1_QUERY="App1Logs_CL | take 10 | project TimeGenerated, AppName, Level, Message | sort by TimeGenerated desc"
APP1_RESULT=$(az monitor log-analytics query \
    --workspace "$WORKSPACE_NAME" \
    --resource-group "$RG_NAME" \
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
    --workspace "$WORKSPACE_NAME" \
    --resource-group "$RG_NAME" \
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

# Query 3: Count logs by app
echo -e "${BLUE}Summary by table:${NC}"
SUMMARY_QUERY="union App1Logs_CL, App2Logs_CL | summarize Count=count() by AppName"
SUMMARY_RESULT=$(az monitor log-analytics query \
    --workspace "$WORKSPACE_NAME" \
    --resource-group "$RG_NAME" \
    --analytics-query "$SUMMARY_QUERY" \
    --output json 2>/dev/null)

if [ "$(echo "$SUMMARY_RESULT" | jq 'length')" -gt 0 ]; then
    echo "$SUMMARY_RESULT" | jq -r '.[] | "  \(.AppName): \(.Count) logs"'
else
    echo -e "${YELLOW}  No logs found in either table${NC}"
fi

echo ""
echo -e "${BLUE}=====================================${NC}"

# Final status
if [ "$APP1_COUNT" -gt 0 ] && [ "$APP2_COUNT" -gt 0 ]; then
    echo -e "${GREEN}✓ SUCCESS: Logs are flowing to both tables!${NC}"
    echo -e "${GREEN}  The DCR setup is working correctly.${NC}"
elif [ "$APP1_COUNT" -gt 0 ] || [ "$APP2_COUNT" -gt 0 ]; then
    echo -e "${YELLOW}⚠ PARTIAL: Only one table has logs.${NC}"
    echo -e "${YELLOW}  Wait a few more minutes or check app endpoints.${NC}"
else
    echo -e "${YELLOW}⚠ NO LOGS YET${NC}"
    echo -e "${YELLOW}  This is normal if you just deployed.${NC}"
    echo -e "${YELLOW}  Logs can take 5-10 minutes to appear.${NC}"
    echo ""
    echo -e "${BLUE}Try these steps:${NC}"
    echo -e "  1. Generate logs by visiting the /generate-logs/5 endpoints"
    echo -e "  2. Wait 5-10 minutes"
    echo -e "  3. Run this script again"
fi

echo -e "${BLUE}=====================================${NC}"
