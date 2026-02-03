const express = require('express');
const { ManagedIdentityCredential } = require('@azure/identity');
const { LogsIngestionClient } = require('@azure/monitor-ingestion');
const {
  generateFirewallLog,
  generateFirewallLogs,
  generatePortScanLogs,
  generateInboundLog,
  generateInboundLogs,
  generateInboundLogsByDomain,
  generateInboundScenario
} = require('./firewall-logs');

const app = express();
const port = process.env.PORT || 8080;

// Configuration from environment variables
const APP_NAME = process.env.APP_NAME || 'UnknownApp';
const DCE_ENDPOINT = process.env.DCE_ENDPOINT;
const DCR_IMMUTABLE_ID = process.env.DCR_IMMUTABLE_ID;
const STREAM_NAME = process.env.STREAM_NAME;
const FIREWALL_STREAM_NAME = process.env.FIREWALL_STREAM_NAME;

console.log(`Starting ${APP_NAME}...`);
console.log(`DCE Endpoint: ${DCE_ENDPOINT}`);
console.log(`DCR Immutable ID: ${DCR_IMMUTABLE_ID}`);
console.log(`Stream Name: ${STREAM_NAME}`);
console.log(`Firewall Stream Name: ${FIREWALL_STREAM_NAME}`);

// Initialize Azure Monitor Ingestion Client
let logsClient = null;
let initializationAttempted = false;
let initializationError = null;

// Create client immediately if config is available (don't test yet)
function createLogsClient() {
  if (initializationAttempted) {
    return;
  }
  initializationAttempted = true;
  
  console.log('=== Creating Azure Monitor client ===');
  console.log(`DCE_ENDPOINT: ${DCE_ENDPOINT || 'MISSING'}`);
  console.log(`DCR_IMMUTABLE_ID: ${DCR_IMMUTABLE_ID || 'MISSING'}`);
  console.log(`STREAM_NAME: ${STREAM_NAME || 'MISSING'}`);
  
  if (!DCE_ENDPOINT || !DCR_IMMUTABLE_ID || !STREAM_NAME) {
    initializationError = 'Missing required environment variables';
    console.error('✗ ' + initializationError);
    return;
  }
  
  try {
    // Create credential - this doesn't actually authenticate yet
    const credential = new ManagedIdentityCredential();
    console.log('ManagedIdentityCredential object created');
    
    // Create client - this doesn't authenticate yet either
    logsClient = new LogsIngestionClient(DCE_ENDPOINT, credential);
    console.log('✓ LogsIngestionClient created (auth will happen on first upload)');
  } catch (error) {
    initializationError = error.message;
    console.error('✗ Failed to create client:', error.message);
  }
}

// Initialize on module load
createLogsClient();

// Function to send logs to Azure Monitor
async function sendToAzureMonitor(logEntry, streamNameOverride = null) {
  if (!logsClient) {
    console.log('✗ Azure Monitor client not available');
    if (initializationError) {
      console.log('  Reason:', initializationError);
    }
    return { success: false, error: initializationError || 'Client not initialized' };
  }

  try {
    const targetStream = streamNameOverride || STREAM_NAME;
    
    const logs = [{
      TimeGenerated: new Date().toISOString(),
      RawData: JSON.stringify(logEntry),
      Message: logEntry.message,
      Level: logEntry.level,
      AppName: APP_NAME
    }];

    console.log(`Uploading log to DCR ${DCR_IMMUTABLE_ID}, stream ${targetStream}`);
    await logsClient.upload(DCR_IMMUTABLE_ID, targetStream, logs);
    console.log(`✓ Log sent to Azure Monitor: ${logEntry.message}`);
    return { success: true };
  } catch (error) {
    console.error('✗ Error sending log to Azure Monitor');
    console.error('Error type:', error.constructor.name);
    console.error('Error message:', error.message);
    if (error.statusCode) console.error('HTTP Status:', error.statusCode);
    if (error.code) console.error('Error code:', error.code);
    if (error.details) console.error('Details:', JSON.stringify(error.details));
    return { success: false, error: error.message, code: error.code, statusCode: error.statusCode };
  }
}

// Generate a random log entry
function generateLog() {
  const levels = ['INFO', 'WARNING', 'ERROR', 'DEBUG'];
  const messages = [
    'Processing request',
    'Database query executed',
    'Cache hit',
    'Cache miss',
    'API call successful',
    'User authenticated',
    'File uploaded',
    'Email sent',
    'Background job completed',
    'Configuration loaded'
  ];

  return {
    level: levels[Math.floor(Math.random() * levels.length)],
    message: messages[Math.floor(Math.random() * messages.length)],
    timestamp: new Date().toISOString(),
    appName: APP_NAME
  };
}

// Generate logs periodically (every 30 seconds)
setInterval(async () => {
  const logEntry = generateLog();
  console.log(`[${logEntry.timestamp}] [${logEntry.level}] ${logEntry.message}`);
  await sendToAzureMonitor(logEntry);
}, 30000);

// Health check endpoint
app.get('/', (req, res) => {
  res.json({
    status: 'healthy',
    appName: APP_NAME,
    azureMonitorConfigured: !!logsClient,
    initializationError: initializationError,
    config: {
      dceEndpoint: DCE_ENDPOINT ? 'SET' : 'MISSING',
      dcrId: DCR_IMMUTABLE_ID ? 'SET' : 'MISSING',
      streamName: STREAM_NAME ? 'SET' : 'MISSING'
    },
    timestamp: new Date().toISOString()
  });
});

// Manual log generation endpoint
app.get('/generate-log', async (req, res) => {
  const logEntry = generateLog();
  console.log(`[${logEntry.timestamp}] [${logEntry.level}] ${logEntry.message}`);
  const result = await sendToAzureMonitor(logEntry);
  res.json({
    message: result.success ? 'Log generated and sent to Azure Monitor' : 'Log generated but failed to send',
    log: logEntry,
    uploadResult: result
  });
});

// Endpoint to generate multiple logs at once
app.get('/generate-logs/:count', async (req, res) => {
  const count = parseInt(req.params.count) || 1;
  const logs = [];
  
  for (let i = 0; i < count; i++) {
    const logEntry = generateLog();
    console.log(`[${logEntry.timestamp}] [${logEntry.level}] ${logEntry.message}`);
    await sendToAzureMonitor(logEntry);
    logs.push(logEntry);
    
    // Small delay between logs
    await new Promise(resolve => setTimeout(resolve, 100));
  }
  
  res.json({
    message: `${count} logs generated and sent`,
    logs: logs
  });
});

// Firewall log generation endpoints
app.get('/firewall/log', async (req, res) => {
  const action = req.query.action || 'Mixed'; // Allow, Deny, or Mixed
  const highRiskPort = req.query.highRisk === 'true';
  
  const log = generateFirewallLog(APP_NAME, action === 'Mixed' ? null : action, highRiskPort);
  console.log(`Generated firewall log: ${log.Action} - ${log.Message}`);
  
  await sendToAzureMonitor(log, FIREWALL_STREAM_NAME);
  res.json({
    message: 'Firewall log generated and sent',
    log: log
  });
});

app.get('/firewall/logs/:count', async (req, res) => {
  const count = parseInt(req.params.count) || 5;
  const action = req.query.action || 'Mixed'; // Allow, Deny, or Mixed
  
  const logs = generateFirewallLogs(APP_NAME, action, count);
  console.log(`Generated ${count} firewall logs (${action})`);
  
  for (const log of logs) {
    await sendToAzureMonitor(log, FIREWALL_STREAM_NAME);
  }
  
  res.json({
    message: `${count} firewall logs generated and sent (${action})`,
    logs: logs,
    summary: {
      allows: logs.filter(l => l.Action === 'Allow').length,
      denies: logs.filter(l => l.Action === 'Deny').length,
      highRiskPorts: logs.filter(l => [22, 445, 1433, 3306, 3389].includes(l.DestinationPort)).length
    }
  });
});

app.get('/firewall/portscan', async (req, res) => {
  const sourceIp = req.query.sourceIp || '10.1.0.10';
  
  const logs = generatePortScanLogs(sourceIp);
  console.log(`Generated port scan logs from ${sourceIp} (${logs.length} attempts)`);
  
  for (const log of logs) {
    await sendToAzureMonitor(log, FIREWALL_STREAM_NAME);
  }
  
  res.json({
    message: `Port scan simulation generated (${logs.length} attempts)`,
    sourceIp: sourceIp,
    portCount: logs.length,
    ports: logs.map(l => l.DestinationPort)
  });
});

app.get('/firewall/threat', async (req, res) => {
  // Generate a denied high-risk port connection
  const log = generateFirewallLog(APP_NAME, 'Deny', true);
  console.log(`Generated threat log: ${log.Message}`);
  
  await sendToAzureMonitor(log, FIREWALL_STREAM_NAME);
  res.json({
    message: 'Threat log generated and sent',
    log: log,
    riskLevel: 'HIGH'
  });
});

app.get('/firewall/demo', async (req, res) => {
  // Generate mixed logs demonstrating different scenarios
  console.log('Starting firewall demo...');
  
  const results = {
    timestamp: new Date().toISOString(),
    appName: APP_NAME,
    logs: []
  };
  
  // 1. Normal allowed traffic
  for (let i = 0; i < 3; i++) {
    const log = generateFirewallLog(APP_NAME, 'Allow');
    await sendToAzureMonitor(log, FIREWALL_STREAM_NAME);
    results.logs.push({ type: 'Allowed', ...log });
  }
  
  // 2. Some denies
  for (let i = 0; i < 2; i++) {
    const log = generateFirewallLog(APP_NAME, 'Deny');
    await sendToAzureMonitor(log, FIREWALL_STREAM_NAME);
    results.logs.push({ type: 'Denied', ...log });
  }
  
  // 3. High-risk port deny
  const threatLog = generateFirewallLog(APP_NAME, 'Deny', true);
  await sendToAzureMonitor(threatLog);
  results.logs.push({ type: 'HighRisk', ...threatLog });
  
  res.json({
    message: 'Firewall demo completed',
    summary: {
      total: results.logs.length,
      allowed: results.logs.filter(l => l.type === 'Allowed').length,
      denied: results.logs.filter(l => l.type === 'Denied').length,
      highRisk: results.logs.filter(l => l.type === 'HighRisk').length
    },
    description: 'Check Log Analytics tables to see how DCR filters routed these logs'
  });
});

// ============================================================================
// INBOUND TRAFFIC ENDPOINTS (External to App)
// ============================================================================

app.get('/firewall/inbound/log', async (req, res) => {
  // Generate a single inbound log
  const log = generateInboundLog(APP_NAME);
  console.log(`Generated inbound log: ${log.Message}`);
  
  await sendToAzureMonitor(log, FIREWALL_STREAM_NAME);
  res.json({
    message: 'Inbound log generated and sent',
    log: log,
    trafficType: 'Inbound',
    domain: log.Fqdn
  });
});

app.get('/firewall/inbound/logs/:count', async (req, res) => {
  const count = Math.min(parseInt(req.params.count) || 5, 50);
  const action = req.query.action || 'Mixed'; // Allow, Deny, or Mixed
  
  const logs = generateInboundLogs(APP_NAME, action, count);
  console.log(`Generated ${logs.length} inbound logs (${action})`);
  
  for (const log of logs) {
    await sendToAzureMonitor(log, FIREWALL_STREAM_NAME);
  }
  
  res.json({
    message: `${count} inbound logs generated and sent (${action})`,
    logs: logs,
    summary: {
      allows: logs.filter(l => l.Action === 'Allow').length,
      denies: logs.filter(l => l.Action === 'Deny').length,
      domains: [...new Set(logs.map(l => l.Fqdn))]
    }
  });
});

app.get('/firewall/inbound/domain/:domain', async (req, res) => {
  const domain = req.params.domain;
  const count = Math.min(parseInt(req.query.count) || 5, 50);
  
  // Generate inbound logs for specific domain
  const logs = generateInboundLogsByDomain(APP_NAME, domain, count);
  console.log(`Generated ${logs.length} inbound logs for domain: ${domain}`);
  
  for (const log of logs) {
    await sendToAzureMonitor(log, FIREWALL_STREAM_NAME);
  }
  
  res.json({
    message: `${count} inbound logs for domain "${domain}" generated and sent`,
    domain: domain,
    logs: logs,
    summary: {
      targetDomain: domain,
      allows: logs.filter(l => l.Action === 'Allow').length,
      denies: logs.filter(l => l.Action === 'Deny').length,
      example_use_case: `In DCR, filter with: where Fqdn == "${domain}"`
    }
  });
});

app.get('/firewall/inbound/scenario', async (req, res) => {
  // Generate realistic inbound scenario: API traffic, DB connections, cache access
  console.log('Starting inbound traffic scenario...');
  
  const results = {
    timestamp: new Date().toISOString(),
    appName: APP_NAME,
    trafficType: 'Inbound',
    logs: []
  };
  
  const logs = generateInboundScenario(APP_NAME);
  
  for (const log of logs) {
    await sendToAzureMonitor(log, FIREWALL_STREAM_NAME);
    results.logs.push(log);
  }
  
  // Dynamically count domains from actual logs (works for App1 or App2)
  const domainCounts = {};
  results.logs.forEach(l => {
    domainCounts[l.Fqdn] = (domainCounts[l.Fqdn] || 0) + 1;
  });
  
  res.json({
    message: 'Inbound traffic scenario completed',
    summary: {
      total: results.logs.length,
      allowed: results.logs.filter(l => l.Action === 'Allow').length,
      denied: results.logs.filter(l => l.Action === 'Deny').length,
      domains: domainCounts
    },
    description: 'Demonstrates domain-based filtering: API traffic → api table, DB traffic → db table, Cache → cache table'
  });
});

app.listen(port, () => {
  console.log(`${APP_NAME} listening on port ${port}`);
  console.log('Endpoints:');
  console.log('  GET / - Health check');
  console.log('  GET /generate-log - Generate a single generic log');
  console.log('  GET /generate-logs/:count - Generate multiple generic logs');
  console.log('');
  console.log('  Firewall Outbound Endpoints:');
  console.log('  GET /firewall/log - Single outbound log (random action)');
  console.log('  GET /firewall/logs/:count?action=Allow|Deny|Mixed - Multiple outbound logs');
  console.log('  GET /firewall/threat - Single threat/high-risk log');
  console.log('  GET /firewall/portscan?sourceIp=10.1.0.10 - Port scanning simulation');
  console.log('  GET /firewall/demo - Demo with mixed scenarios');
  console.log('');
  console.log('  Firewall Inbound Endpoints (for domain-based DCR filtering):');
  console.log('  GET /firewall/inbound/log - Single inbound log');
  console.log('  GET /firewall/inbound/logs/:count?action=Allow|Deny|Mixed - Multiple inbound logs');
  console.log('  GET /firewall/inbound/domain/:domain - Logs for specific domain (domain-based filtering test)');
  console.log('  GET /firewall/inbound/scenario - Realistic mix: API, DB, and cache traffic');
  console.log('App started successfully!');
  
  // Defer initial log generation to avoid blocking startup
  setTimeout(() => {
    const initialLog = generateLog();
    console.log(`[${initialLog.timestamp}] [${initialLog.level}] ${APP_NAME} started`);
    sendToAzureMonitor(initialLog);
  }, 1000);
});
