const express = require('express');
const { DefaultAzureCredential } = require('@azure/identity');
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
let logsClient;
if (DCE_ENDPOINT && DCR_IMMUTABLE_ID && STREAM_NAME) {
  const credential = new DefaultAzureCredential();
  logsClient = new LogsIngestionClient(DCE_ENDPOINT, credential);
  console.log('Azure Monitor Ingestion Client initialized');
} else {
  console.warn('Missing DCR configuration - logs will only be printed to console');
}

// Function to send logs to Azure Monitor
async function sendToAzureMonitor(logEntry) {
  if (!logsClient) {
    console.log('Azure Monitor not configured, skipping upload');
    return;
  }

  try {
    const logs = [{
      TimeGenerated: new Date().toISOString(),
      RawData: JSON.stringify(logEntry),
      Message: logEntry.message,
      Level: logEntry.level,
      AppName: APP_NAME
    }];

    await logsClient.upload(DCR_IMMUTABLE_ID, STREAM_NAME, logs);
    console.log(`✓ Log sent to Azure Monitor: ${logEntry.message}`);
  } catch (error) {
    console.error('Error sending log to Azure Monitor:', error.message);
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
    timestamp: new Date().toISOString(),
    azureMonitorConfigured: !!logsClient
  });
});

// Manual log generation endpoint
app.get('/generate-log', async (req, res) => {
  const logEntry = generateLog();
  console.log(`[${logEntry.timestamp}] [${logEntry.level}] ${logEntry.message}`);
  await sendToAzureMonitor(logEntry);
  res.json({
    message: 'Log generated and sent',
    log: logEntry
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
  
  // Generate initial log
  const initialLog = generateLog();
  console.log(`[${initialLog.timestamp}] [${initialLog.level}] ${APP_NAME} started`);
  sendToAzureMonitor(initialLog);
});
