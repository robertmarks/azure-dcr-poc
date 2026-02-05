// Parameters
param location string = 'uksouth'
param workspaceName string = 'law-dcr-demo-${uniqueString(resourceGroup().id)}'
param appServicePlanName string = 'asp-dcr-demo-${uniqueString(resourceGroup().id)}'
param app1Name string = 'app1-dcr-demo-${uniqueString(resourceGroup().id)}'
param app2Name string = 'app2-dcr-demo-${uniqueString(resourceGroup().id)}'
@description('ObjectId of Azure Monitor service principal for Event Hub Data Sender role (optional)')
param azureMonitorPrincipalId string = ''
@description('Deploy data collection rules in this deployment (set false for first pass if tables not active yet)')
param deployDcrs bool = true

var uniqueSuffix = uniqueString(resourceGroup().id)
var enableSenderRole = azureMonitorPrincipalId != ''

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
      appSettings: concat(
        [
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
        ],
        deployDcrs ? [
          {
            name: 'DCR_IMMUTABLE_ID'
            #disable-next-line BCP318
            value: dcr1.properties.immutableId
          }
        ] : []
      )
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
      appSettings: concat(
        [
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
        ],
        deployDcrs ? [
          {
            name: 'DCR_IMMUTABLE_ID'
            #disable-next-line BCP318
            value: dcr2.properties.immutableId
          }
        ] : []
      )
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
resource dcr1 'Microsoft.Insights/dataCollectionRules@2022-06-01' = if (deployDcrs) {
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
resource dcr2 'Microsoft.Insights/dataCollectionRules@2022-06-01' = if (deployDcrs) {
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
resource app1DcrRoleAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (deployDcrs) {
  scope: dcr1
  name: guid(app1.id, dcr1.id, 'Monitoring Metrics Publisher')
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '3913510d-42f4-4e42-8a64-420c390055eb') // Monitoring Metrics Publisher
    principalId: app1.identity.principalId
    principalType: 'ServicePrincipal'
  }
}

resource app2DcrRoleAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (deployDcrs) {
  scope: dcr2
  name: guid(app2.id, dcr2.id, 'Monitoring Metrics Publisher')
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '3913510d-42f4-4e42-8a64-420c390055eb') // Monitoring Metrics Publisher
    principalId: app2.identity.principalId
    principalType: 'ServicePrincipal'
  }
}

// Management (secondary) Log Analytics Workspace
resource lawManagement 'Microsoft.OperationalInsights/workspaces@2023-09-01' = {
  name: 'law-mgmt-${uniqueSuffix}'
  location: location
  properties: {
    sku: {
      name: 'PerGB2018'
    }
    retentionInDays: 30
  }
}

// Firewall tables in Management LAW
resource mgmtApp1FirewallTable 'Microsoft.OperationalInsights/workspaces/tables@2022-10-01' = {
  parent: lawManagement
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

resource mgmtApp2FirewallTable 'Microsoft.OperationalInsights/workspaces/tables@2022-10-01' = {
  parent: lawManagement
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

// Event Hub Namespace (Management)
resource eventHubNamespace 'Microsoft.EventHub/namespaces@2024-01-01' = {
  name: 'evhns-mgmt-${uniqueSuffix}'
  location: location
  sku: {
    name: 'Standard'
    tier: 'Standard'
    capacity: 1
  }
  properties: {
    minimumTlsVersion: '1.2'
    publicNetworkAccess: 'Enabled'
  }
}

// Event Hub (bridge): Primary LAW → Management LAW
resource eventHubBridge 'Microsoft.EventHub/namespaces/eventhubs@2024-01-01' = {
  parent: eventHubNamespace
  name: 'firewall-bridge'
  properties: {
    messageRetentionInDays: 1
    partitionCount: 2
  }
}

resource eventHubBridgeConsumerGroup 'Microsoft.EventHub/namespaces/eventhubs/consumergroups@2024-01-01' = {
  parent: eventHubBridge
  name: 'dcr-ingest'
}

// Event Hub (SIEM): Management LAW → SIEM
resource eventHubSiem 'Microsoft.EventHub/namespaces/eventhubs@2024-01-01' = {
  parent: eventHubNamespace
  name: 'firewall-siem'
  properties: {
    messageRetentionInDays: 7
    partitionCount: 4
  }
}

// Data Export: Primary LAW → Event Hub (bridge) for Firewall tables only
resource dataExportFirewallBridge 'Microsoft.OperationalInsights/workspaces/dataExports@2020-08-01' = {
  parent: workspace
  name: 'export-firewall-to-bridge'
  properties: {
    destination: {
      resourceId: eventHubNamespace.id
      metaData: {
        eventHubName: eventHubBridge.name
      }
    }
    tableNames: [
      'App1Firewall_CL'
      'App2Firewall_CL'
    ]
    enable: true
  }
  dependsOn: [
    workspace
    eventHubNamespace
    eventHubBridge
  ]
}

// DCR: Event Hub → Management LAW (simplified, following Microsoft template pattern)
resource dcrFirewallToManagement 'Microsoft.Insights/dataCollectionRules@2022-06-01' = if (deployDcrs) {
  name: 'dcr-firewall-to-mgmt-${uniqueSuffix}'
  location: location
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    dataCollectionEndpointId: dataCollectionEndpoint.id
    dataSources: {
      dataImports: {
        eventHub: {
          name: 'firewallBridgeImport'
          consumerGroup: eventHubBridgeConsumerGroup.name
          stream: 'Custom-FirewallExport'
        }
      }
    }
    destinations: {
      logAnalytics: [
        {
          name: 'managementLaw'
          workspaceResourceId: lawManagement.id
        }
      ]
    }
    streamDeclarations: {
      'Custom-FirewallExport': {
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
    dataFlows: [
      {
        streams: [
          'Custom-FirewallExport'
        ]
        destinations: [
          'managementLaw'
        ]
        transformKql: 'source'
        outputStream: 'Custom-App1Firewall_CL'
      }
    ]
  }
  dependsOn: [
    lawManagement
    mgmtApp1FirewallTable
    eventHubBridge
    dataExportFirewallBridge
  ]
}

// Role assignment: DCR reads from Event Hub (Data Receiver)
resource dcrEventHubReceiverRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (deployDcrs) {
  #disable-next-line BCP318
  name: guid(eventHubBridge.id, dcrFirewallToManagement.id, 'eventhub-receiver')
  scope: eventHubBridge
  #disable-next-line BCP318
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', 'a638d3c7-ab3a-418d-83e6-5f17a39d4fde')
    principalId: dcrFirewallToManagement.identity.principalId
    principalType: 'ServicePrincipal'
  }
}

// Optional: grant Azure Monitor permission to send to Event Hub (Data Export)
resource eventHubSenderRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (enableSenderRole) {
  name: guid(eventHubNamespace.id, azureMonitorPrincipalId, 'eventhub-sender')
  scope: eventHubNamespace
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '2e2c6c4f-0bb3-4f26-9fe1-6d9e27b3d5f7')
    principalId: azureMonitorPrincipalId
    principalType: 'ServicePrincipal'
  }
}

// Data Export: Management LAW → SIEM Event Hub (firewall tables only)
resource dataExportFirewallSiem 'Microsoft.OperationalInsights/workspaces/dataExports@2020-08-01' = {
  parent: lawManagement
  name: 'export-firewall-to-siem'
  properties: {
    destination: {
      resourceId: eventHubNamespace.id
      metaData: {
        eventHubName: eventHubSiem.name
      }
    }
    tableNames: [
      'App1Firewall_CL'
      'App2Firewall_CL'
    ]
    enable: true
  }
  dependsOn: [
    lawManagement
    eventHubNamespace
    eventHubSiem
    mgmtApp1FirewallTable
    mgmtApp2FirewallTable
  ]
}

// Outputs
output workspaceName string = workspace.name
output workspaceId string = workspace.properties.customerId
output app1Name string = app1.name
output app1Url string = 'https://${app1.properties.defaultHostName}'
output app2Name string = app2.name
output app2Url string = 'https://${app2.properties.defaultHostName}'
output dceEndpoint string = dataCollectionEndpoint.properties.logsIngestion.endpoint
#disable-next-line BCP318
output dcr1ImmutableId string = deployDcrs ? dcr1.properties.immutableId : ''
#disable-next-line BCP318
output dcr2ImmutableId string = deployDcrs ? dcr2.properties.immutableId : ''
output managementWorkspaceName string = lawManagement.name
output eventHubNamespaceName string = eventHubNamespace.name
output eventHubBridgeName string = eventHubBridge.name
output eventHubSiemName string = eventHubSiem.name
