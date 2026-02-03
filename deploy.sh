#!/bin/bash

# Exit on any error
set -e

# Colors for output
GREEN='\033[0;32m'
BLUE='\033[0;34m'
RED='\033[0;31m'
NC='\033[0m' # No Color

echo -e "${BLUE}=====================================${NC}"
echo -e "${BLUE}Azure DCR Demo Deployment Script${NC}"
echo -e "${BLUE}=====================================${NC}"
echo ""

# Check if logged in to Azure
echo -e "${BLUE}Checking Azure login status...${NC}"
if ! az account show &> /dev/null; then
    echo -e "${RED}Not logged in to Azure. Please run 'az login' first.${NC}"
    exit 1
fi

# Get current subscription
SUBSCRIPTION=$(az account show --query name -o tsv)
echo -e "${GREEN}✓ Logged in to Azure${NC}"
echo -e "  Subscription: ${SUBSCRIPTION}"
echo ""

# Prompt for resource group name
read -p "Enter resource group name (default: rg-dcr-demo): " RG_NAME
RG_NAME=${RG_NAME:-rg-dcr-demo}

# Prompt for location
read -p "Enter Azure region (default: uksouth): " LOCATION
LOCATION=${LOCATION:-uksouth}

echo ""
echo -e "${BLUE}Creating resource group...${NC}"
az group create --name "$RG_NAME" --location "$LOCATION" --output none
echo -e "${GREEN}✓ Resource group created: $RG_NAME${NC}"
echo ""

echo -e "${BLUE}Deploying infrastructure (this may take 5-10 minutes)...${NC}"
DEPLOYMENT_OUTPUT=$(az deployment group create \
  --resource-group "$RG_NAME" \
  --template-file main.bicep \
  --query 'properties.outputs' \
  --output json)

if [ $? -eq 0 ]; then
    echo -e "${GREEN}✓ Infrastructure deployed successfully!${NC}"
    echo ""
    
    # Parse outputs
    WORKSPACE_NAME=$(echo "$DEPLOYMENT_OUTPUT" | jq -r '.workspaceName.value')
    APP1_NAME=$(echo "$DEPLOYMENT_OUTPUT" | jq -r '.app1Name.value')
    APP2_NAME=$(echo "$DEPLOYMENT_OUTPUT" | jq -r '.app2Name.value')
    APP1_URL=$(echo "$DEPLOYMENT_OUTPUT" | jq -r '.app1Url.value')
    APP2_URL=$(echo "$DEPLOYMENT_OUTPUT" | jq -r '.app2Url.value')
    
    echo -e "${BLUE}Deployment Information:${NC}"
    echo -e "  Resource Group: ${GREEN}$RG_NAME${NC}"
    echo -e "  Log Analytics Workspace: ${GREEN}$WORKSPACE_NAME${NC}"
    echo -e "  App 1: ${GREEN}$APP1_NAME${NC}"
    echo -e "    URL: ${GREEN}$APP1_URL${NC}"
    echo -e "  App 2: ${GREEN}$APP2_NAME${NC}"
    echo -e "    URL: ${GREEN}$APP2_URL${NC}"
    echo ""
    
    # Save outputs to file
    echo "$DEPLOYMENT_OUTPUT" > deployment-outputs.json
    echo -e "${GREEN}✓ Deployment outputs saved to deployment-outputs.json${NC}"
    echo ""
    
    echo -e "${BLUE}Deploying application code...${NC}"
    
    # Deploy to App 1
    echo -e "  Deploying to ${APP1_NAME}..."
    cd app
    zip -q -r ../app.zip .
    cd ..
    
    az webapp deploy \
      --resource-group "$RG_NAME" \
      --name "$APP1_NAME" \
      --src-path app.zip \
      --type zip \
      --output none
    
    echo -e "${GREEN}  ✓ App 1 deployed${NC}"
    
    # Deploy to App 2
    echo -e "  Deploying to ${APP2_NAME}..."
    az webapp deploy \
      --resource-group "$RG_NAME" \
      --name "$APP2_NAME" \
      --src-path app.zip \
      --type zip \
      --output none
    
    echo -e "${GREEN}  ✓ App 2 deployed${NC}"
    
    # Cleanup
    rm app.zip
    
    echo ""
    echo -e "${GREEN}=====================================${NC}"
    echo -e "${GREEN}Deployment Complete!${NC}"
    echo -e "${GREEN}=====================================${NC}"
    echo ""
    echo -e "${BLUE}Next Steps:${NC}"
    echo -e "1. Wait 2-3 minutes for apps to start"
    echo -e "2. Generate firewall logs by visiting:"
    echo -e "   ${GREEN}Outbound Logs:${NC}"
    echo -e "     $APP1_URL/firewall/demo (generates mixed outbound logs)"
    echo -e "     $APP1_URL/firewall/logs/10 (10 outbound logs)"
    echo -e "     $APP2_URL/firewall/demo"
    echo -e "   ${GREEN}Inbound Logs:${NC}"
    echo -e "     $APP1_URL/firewall/inbound/log (single inbound log)"
    echo -e "     $APP1_URL/firewall/inbound/logs/10 (10 inbound logs)"
    echo -e "     $APP1_URL/firewall/inbound/domain/api.example.com?count=5 (domain-specific)"
    echo -e "     $APP2_URL/firewall/inbound/scenario (realistic API/DB/cache mix)"
    echo -e "3. Wait 5-10 minutes for logs to appear in Log Analytics"
    echo -e "4. Run verification queries:"
    echo -e "   ${GREEN}./verify-logs.sh $RG_NAME $WORKSPACE_NAME${NC}"
    echo ""
    echo -e "Or view logs in Azure Portal:"
    echo -e "  ${BLUE}https://portal.azure.com/#@/resource/subscriptions/$(az account show --query id -o tsv)/resourceGroups/$RG_NAME/providers/Microsoft.OperationalInsights/workspaces/$WORKSPACE_NAME/logs${NC}"
    
else
    echo -e "${RED}✗ Deployment failed${NC}"
    exit 1
fi
