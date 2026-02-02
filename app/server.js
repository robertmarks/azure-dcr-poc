const express = require('express');
const { ManagedIdentityCredential } = require('@azure/identity');
const { LogsIngestionClient } = require('@azure/monitor-ingestion');

const app = express();
const port = process.env.PORT || 8080;

// Configuration from environment variables
const APP_NAME = process.env.APP_NAME || 'UnknownApp';
const DCE_ENDPOINT = process.env.DCE_ENDPOINT;
const DCR_IMMUTABLE_ID = process.env.DCR_IMMUTABLE_ID;
const STREAM_NAME = process.env.STREAM_NAME;

console.log(`Starting ${APP_NAME}...`);
console.log(`DCE Endpoint: ${DCE_ENDPOINT}`);
console.log(`DCR Immutable ID: ${DCR_IMMUTABLE_ID}`);
console.log(`Stream Name: ${STREAM_NAME}`);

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
async function sendToAzureMonitor(logEntry) {
  if (!logsClient) {
    console.log('✗ Azure Monitor client not available');
    if (initializationError) {
      console.log('  Reason:', initializationError);
    }
    return { success: false, error: initializationError || 'Client not initialized' };
  }

  try {
    const logs = [{
      TimeGenerated: new Date().toISOString(),
      RawData: JSON.stringify(logEntry),
      Message: logEntry.message,
      Level: logEntry.level,
      AppName: APP_NAME
    }];

    console.log(`Uploading log to DCR ${DCR_IMMUTABLE_ID}, stream ${STREAM_NAME}`);
    await logsClient.upload(DCR_IMMUTABLE_ID, STREAM_NAME, logs);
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

app.listen(port, () => {
  console.log(`${APP_NAME} listening on port ${port}`);
  console.log('Endpoints:');
  console.log('  GET / - Health check');
  console.log('  GET /generate-log - Generate a single log');
  console.log('  GET /generate-logs/:count - Generate multiple logs');
  console.log('App started successfully!');
  
  // Defer initial log generation to avoid blocking startup
  setTimeout(() => {
    const initialLog = generateLog();
    console.log(`[${initialLog.timestamp}] [${initialLog.level}] ${APP_NAME} started`);
    sendToAzureMonitor(initialLog);
  }, 1000);
});
