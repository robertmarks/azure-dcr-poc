// Parameters
param location string = 'uksouth'
param workspaceName string = 'law-dcr-demo-${uniqueString(resourceGroup().id)}'
param appServicePlanName string = 'asp-dcr-demo-${uniqueString(resourceGroup().id)}'
param app1Name string = 'app1-dcr-demo-${uniqueString(resourceGroup().id)}'
param app2Name string = 'app2-dcr-demo-${uniqueString(resourceGroup().id)}'

// Log Analytics Workspace
resource workspace 'Microsoft.OperationalInsights/workspaces@2022-10-01' = {
  name: workspaceName
  location: location
  properties: {
    sku: {
      name: 'PerGB2018'
    }
    retentionInDays: 30
  }
}

// Custom table for basic logs (App1)
resource customTable1 'Microsoft.OperationalInsights/workspaces/tables@2022-10-01' = {
  parent: workspace
  name: 'App1Logs_CL'
  properties: {
    schema: {
      name: 'App1Logs_CL'
      columns: [
        {
          name: 'TimeGenerated'
          type: 'datetime'
        }
        {
          name: 'RawData'
          type: 'string'
        }
        {
          name: 'Message'
          type: 'string'
        }
        {
          name: 'Level'
          type: 'string'
        }
        {
          name: 'AppName'
          type: 'string'
        }
      ]
    }
  }
}

// Custom table for firewall logs (App1)
resource customTable1Firewall 'Microsoft.OperationalInsights/workspaces/tables@2022-10-01' = {
  parent: workspace
  name: 'App1Firewall_CL'
  properties: {
    schema: {
      name: 'App1Firewall_CL'
      columns: [
        {
          name: 'TimeGenerated'
          type: 'datetime'
        }
        {
          name: 'RawData'
          type: 'string'
        }
        {
          name: 'Message'
          type: 'string'
        }
        {
          name: 'Level'
          type: 'string'
        }
        {
          name: 'AppName'
          type: 'string'
        }
        {
          name: 'SourceIP'
          type: 'string'
        }
        {
          name: 'DestinationIP'
          type: 'string'
        }
        {
          name: 'DestinationPort'
          type: 'int'
        }
        {
          name: 'Protocol'
          type: 'string'
        }
        {
          name: 'Fqdn'
          type: 'string'
        }
        {
          name: 'Action'
          type: 'string'
        }
        {
          name: 'BytesSent'
          type: 'long'
        }
        {
          name: 'BytesReceived'
          type: 'long'
        }
        {
          name: 'ThreatIndicator'
          type: 'string'
        }
        {
          name: 'TrafficType'
          type: 'string'
        }
      ]
    }
  }
}

// Custom table for basic logs (App2)
resource customTable2 'Microsoft.OperationalInsights/workspaces/tables@2022-10-01' = {
  parent: workspace
  name: 'App2Logs_CL'
  properties: {
    schema: {
      name: 'App2Logs_CL'
      columns: [
        {
          name: 'TimeGenerated'
          type: 'datetime'
        }
        {
          name: 'RawData'
          type: 'string'
        }
        {
          name: 'Message'
          type: 'string'
        }
        {
          name: 'Level'
          type: 'string'
        }
        {
          name: 'AppName'
          type: 'string'
        }
      ]
    }
  }
}

// Custom table for firewall logs (App2)
resource customTable2Firewall 'Microsoft.OperationalInsights/workspaces/tables@2022-10-01' = {
  parent: workspace
  name: 'App2Firewall_CL'
  properties: {
    schema: {
      name: 'App2Firewall_CL'
      columns: [
        {
          name: 'TimeGenerated'
          type: 'datetime'
        }
        {
          name: 'RawData'
          type: 'string'
        }
        {
          name: 'Message'
          type: 'string'
        }
        {
          name: 'Level'
          type: 'string'
        }
        {
          name: 'AppName'
          type: 'string'
        }
        {
          name: 'SourceIP'
          type: 'string'
        }
        {
          name: 'DestinationIP'
          type: 'string'
        }
        {
          name: 'DestinationPort'
          type: 'int'
        }
        {
          name: 'Protocol'
          type: 'string'
        }
        {
          name: 'Fqdn'
          type: 'string'
        }
        {
          name: 'Action'
          type: 'string'
        }
        {
          name: 'BytesSent'
          type: 'long'
        }
        {
          name: 'BytesReceived'
          type: 'long'
        }
        {
          name: 'ThreatIndicator'
          type: 'string'
        }
        {
          name: 'TrafficType'
          type: 'string'
        }
      ]
    }
  }
}

// App Service Plan
resource appServicePlan 'Microsoft.Web/serverfarms@2022-09-01' = {
  name: appServicePlanName
  location: location
  sku: {
    name: 'B1'
    tier: 'Basic'
  }
  kind: 'linux'
  properties: {
    reserved: true
  }
}

// App Service 1
resource app1 'Microsoft.Web/sites@2022-09-01' = {
  name: app1Name
  location: location
  kind: 'app,linux'
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    serverFarmId: appServicePlan.id
    siteConfig: {
      linuxFxVersion: 'NODE|20-lts'
      appSettings: [
        {
          name: 'SCM_DO_BUILD_DURING_DEPLOYMENT'
          value: 'true'
        }
        {
          name: 'WEBSITE_NODE_DEFAULT_VERSION'
          value: '~20'
        }
        {
          name: 'APP_NAME'
          value: 'App1'
        }
        {
          name: 'DCR_IMMUTABLE_ID'
          value: dcr1.properties.immutableId
        }
        {
          name: 'DCE_ENDPOINT'
          value: dataCollectionEndpoint.properties.logsIngestion.endpoint
        }
        {
          name: 'STREAM_NAME'
          value: 'Custom-App1Logs_CL'
        }
        {
          name: 'FIREWALL_STREAM_NAME'
          value: 'Custom-App1Firewall_CL'
        }
      ]
    }
  }
}

// App Service 2
resource app2 'Microsoft.Web/sites@2022-09-01' = {
  name: app2Name
  location: location
  kind: 'app,linux'
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    serverFarmId: appServicePlan.id
    siteConfig: {
      linuxFxVersion: 'NODE|20-lts'
      appCommandLine: 'npm start'
      appSettings: [
        {
          name: 'SCM_DO_BUILD_DURING_DEPLOYMENT'
          value: 'true'
        }
        {
          name: 'WEBSITE_NODE_DEFAULT_VERSION'
          value: '~20'
        }
        {
          name: 'APP_NAME'
          value: 'App2'
        }
        {
          name: 'DCR_IMMUTABLE_ID'
          value: dcr2.properties.immutableId
        }
        {
          name: 'DCE_ENDPOINT'
          value: dataCollectionEndpoint.properties.logsIngestion.endpoint
        }
        {
          name: 'STREAM_NAME'
          value: 'Custom-App2Logs_CL'
        }
        {
          name: 'FIREWALL_STREAM_NAME'
          value: 'Custom-App2Firewall_CL'
        }
      ]
    }
  }
}

// Data Collection Endpoint
resource dataCollectionEndpoint 'Microsoft.Insights/dataCollectionEndpoints@2022-06-01' = {
  name: 'dce-dcr-demo-${uniqueString(resourceGroup().id)}'
  location: location
  properties: {
    networkAcls: {
      publicNetworkAccess: 'Enabled'
    }
  }
}

// Data Collection Rule for App1 (handles both basic and firewall logs)
resource dcr1 'Microsoft.Insights/dataCollectionRules@2022-06-01' = {
  name: 'dcr-app1-${uniqueString(resourceGroup().id)}'
  location: location
  properties: {
    dataCollectionEndpointId: dataCollectionEndpoint.id
    streamDeclarations: {
      'Custom-App1Logs_CL': {
        columns: [
          {
            name: 'TimeGenerated'
            type: 'datetime'
          }
          {
            name: 'RawData'
            type: 'string'
          }
          {
            name: 'Message'
            type: 'string'
          }
          {
            name: 'Level'
            type: 'string'
          }
          {
            name: 'AppName'
            type: 'string'
          }
        ]
      }
      'Custom-App1Firewall_CL': {
        columns: [
          {
            name: 'TimeGenerated'
            type: 'datetime'
          }
          {
            name: 'RawData'
            type: 'string'
          }
          {
            name: 'Message'
            type: 'string'
          }
          {
            name: 'Level'
            type: 'string'
          }
          {
            name: 'AppName'
            type: 'string'
          }
          {
            name: 'SourceIP'
            type: 'string'
          }
          {
            name: 'DestinationIP'
            type: 'string'
          }
          {
            name: 'DestinationPort'
            type: 'int'
          }
          {
            name: 'Protocol'
            type: 'string'
          }
          {
            name: 'Fqdn'
            type: 'string'
          }
          {
            name: 'Action'
            type: 'string'
          }
          {
            name: 'BytesSent'
            type: 'long'
          }
          {
            name: 'BytesReceived'
            type: 'long'
          }
          {
            name: 'ThreatIndicator'
            type: 'string'
          }
          {
            name: 'TrafficType'
            type: 'string'
          }
        ]
      }
    }
    destinations: {
      logAnalytics: [
        {
          workspaceResourceId: workspace.id
          name: 'centralWorkspace'
        }
      ]
    }
    dataFlows: [
      {
        streams: [
          'Custom-App1Logs_CL'
        ]
        destinations: [
          'centralWorkspace'
        ]
        transformKql: 'source | project TimeGenerated, RawData, Message, Level, AppName'
        outputStream: 'Custom-App1Logs_CL'
      }
      {
        streams: [
          'Custom-App1Firewall_CL'
        ]
        destinations: [
          'centralWorkspace'
        ]
        transformKql: 'source | project TimeGenerated, RawData, Message, Level, AppName, SourceIP, DestinationIP, DestinationPort, Protocol, Fqdn, Action, BytesSent, BytesReceived, ThreatIndicator, TrafficType'
        outputStream: 'Custom-App1Firewall_CL'
      }
    ]
  }
  dependsOn: [
    customTable1
    customTable1Firewall
  ]
}

// Data Collection Rule for App2 (handles both basic and firewall logs)
resource dcr2 'Microsoft.Insights/dataCollectionRules@2022-06-01' = {
  name: 'dcr-app2-${uniqueString(resourceGroup().id)}'
  location: location
  properties: {
    dataCollectionEndpointId: dataCollectionEndpoint.id
    streamDeclarations: {
      'Custom-App2Logs_CL': {
        columns: [
          {
            name: 'TimeGenerated'
            type: 'datetime'
          }
          {
            name: 'RawData'
            type: 'string'
          }
          {
            name: 'Message'
            type: 'string'
          }
          {
            name: 'Level'
            type: 'string'
          }
          {
            name: 'AppName'
            type: 'string'
          }
        ]
      }
      'Custom-App2Firewall_CL': {
        columns: [
          {
            name: 'TimeGenerated'
            type: 'datetime'
          }
          {
            name: 'RawData'
            type: 'string'
          }
          {
            name: 'Message'
            type: 'string'
          }
          {
            name: 'Level'
            type: 'string'
          }
          {
            name: 'AppName'
            type: 'string'
          }
          {
            name: 'SourceIP'
            type: 'string'
          }
          {
            name: 'DestinationIP'
            type: 'string'
          }
          {
            name: 'DestinationPort'
            type: 'int'
          }
          {
            name: 'Protocol'
            type: 'string'
          }
          {
            name: 'Fqdn'
            type: 'string'
          }
          {
            name: 'Action'
            type: 'string'
          }
          {
            name: 'BytesSent'
            type: 'long'
          }
          {
            name: 'BytesReceived'
            type: 'long'
          }
          {
            name: 'ThreatIndicator'
            type: 'string'
          }
          {
            name: 'TrafficType'
            type: 'string'
          }
        ]
      }
    }
    destinations: {
      logAnalytics: [
        {
          workspaceResourceId: workspace.id
          name: 'centralWorkspace'
        }
      ]
    }
    dataFlows: [
      {
        streams: [
          'Custom-App2Logs_CL'
        ]
        destinations: [
          'centralWorkspace'
        ]
        transformKql: 'source | project TimeGenerated, RawData, Message, Level, AppName'
        outputStream: 'Custom-App2Logs_CL'
      }
      {
        streams: [
          'Custom-App2Firewall_CL'
        ]
        destinations: [
          'centralWorkspace'
        ]
        transformKql: 'source | project TimeGenerated, RawData, Message, Level, AppName, SourceIP, DestinationIP, DestinationPort, Protocol, Fqdn, Action, BytesSent, BytesReceived, ThreatIndicator, TrafficType'
        outputStream: 'Custom-App2Firewall_CL'
      }
    ]
  }
  dependsOn: [
    customTable2
    customTable2Firewall
  ]
}

// Role assignments for App Services to send data to DCRs
resource app1DcrRoleAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  scope: dcr1
  name: guid(app1.id, dcr1.id, 'Monitoring Metrics Publisher')
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '3913510d-42f4-4e42-8a64-420c390055eb') // Monitoring Metrics Publisher
    principalId: app1.identity.principalId
    principalType: 'ServicePrincipal'
  }
}

resource app2DcrRoleAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  scope: dcr2
  name: guid(app2.id, dcr2.id, 'Monitoring Metrics Publisher')
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '3913510d-42f4-4e42-8a64-420c390055eb') // Monitoring Metrics Publisher
    principalId: app2.identity.principalId
    principalType: 'ServicePrincipal'
  }
}

// Outputs
output workspaceName string = workspace.name
output workspaceId string = workspace.properties.customerId
output app1Name string = app1.name
output app1Url string = 'https://${app1.properties.defaultHostName}'
output app2Name string = app2.name
output app2Url string = 'https://${app2.properties.defaultHostName}'
output dceEndpoint string = dataCollectionEndpoint.properties.logsIngestion.endpoint
output dcr1ImmutableId string = dcr1.properties.immutableId
output dcr2ImmutableId string = dcr2.properties.immutableId
