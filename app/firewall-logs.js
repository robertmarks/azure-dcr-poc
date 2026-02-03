/**
 * Firewall Log Generator
 * Generates realistic firewall logs for DCR filtering demonstration
 * Supports both outbound (app to external) and inbound (external to app) traffic
 */

// Define app IP ranges (App1 and App2)
const APP_CONFIGS = {
  'App1': {
    sourceIps: ['10.1.0.10', '10.1.0.11', '10.1.0.12'],
    destinationPorts: [443, 80, 3306, 22, 5432],
    fqdns: ['api.example.com', 'db.internal.com', 'cache.local']
  },
  'App2': {
    sourceIps: ['10.2.0.20', '10.2.0.21', '10.2.0.22'],
    destinationPorts: [443, 80, 1433, 8080, 6379],
    fqdns: ['services.example.com', 'warehouse.internal.com', 'queue.local']
  }
};

// ============================================================================
// OUTBOUND TRAFFIC FUNCTIONS
// ============================================================================

/**
 * Generate a firewall log entry (outbound: app to external)
 * @param {string} appName - 'App1' or 'App2'
 * @param {string} action - 'Allow' or 'Deny'
 * @param {boolean} isHighRiskPort - Force high-risk port
 * @returns {object} Firewall log entry
 */
function generateFirewallLog(appName = 'App1', action = null, isHighRiskPort = false) {
  const config = APP_CONFIGS[appName] || APP_CONFIGS['App1'];
  
  // Determine action
  if (!action) {
    action = Math.random() > 0.3 ? 'Allow' : 'Deny';
  }
  
  // Select random source IP for this app
  const sourceIp = config.sourceIps[Math.floor(Math.random() * config.sourceIps.length)];
  
  // Select destination
  const destIp = `203.0.113.${Math.floor(Math.random() * 255)}`;
  
  // Select port (high-risk for denies, varied for allows)
  let destinationPort;
  if (isHighRiskPort || (action === 'Deny' && Math.random() > 0.5)) {
    // High-risk ports: SSH (22), RDP (3389), SMB (445), SQL (1433), MySQL (3306)
    destinationPort = [22, 3389, 445, 1433, 3306][Math.floor(Math.random() * 5)];
  } else {
    destinationPort = config.destinationPorts[Math.floor(Math.random() * config.destinationPorts.length)];
  }
  
  // Determine protocol
  const protocols = ['TCP', 'UDP'];
  const protocol = protocols[Math.floor(Math.random() * protocols.length)];
  
  // Select FQDN
  const fqdn = config.fqdns[Math.floor(Math.random() * config.fqdns.length)];
  
  // Generate threat indicator for some denies
  let threatIndicator = null;
  if (action === 'Deny' && Math.random() > 0.7) {
    threatIndicator = ['ThreatIntel-Match', 'GeoBlocked', 'RateLimitExceeded', 'SuspiciousPattern'][Math.floor(Math.random() * 4)];
  }
  
  // Bytes transferred
  const bytesSent = Math.floor(Math.random() * 1000000);
  const bytesReceived = Math.floor(Math.random() * 1000000);
  
  // Create message
  const threatMsg = threatIndicator ? ` [${threatIndicator}]` : '';
  const message = `${action} ${protocol} from ${sourceIp} to ${destIp}:${destinationPort} (${fqdn})${threatMsg}`;
  
  return {
    TimeGenerated: new Date().toISOString(),
    SourceIP: sourceIp,
    DestinationIP: destIp,
    DestinationPort: destinationPort,
    Protocol: protocol,
    Fqdn: fqdn,
    Action: action,
    BytesSent: bytesSent,
    BytesReceived: bytesReceived,
    ThreatIndicator: threatIndicator,
    AppName: appName,
    TrafficType: 'Outbound',
    Message: message,
    RawData: JSON.stringify({
      SourceIP: sourceIp,
      DestinationIP: destIp,
      DestinationPort: destinationPort,
      Protocol: protocol,
      Fqdn: fqdn,
      Action: action,
      TrafficType: 'Outbound',
      ThreatIndicator: threatIndicator
    })
  };
}

/**
 * Generate multiple outbound logs with specific characteristics
 * @param {string} appName - 'App1' or 'App2'
 * @param {string} action - 'Allow', 'Deny', or 'Mixed'
 * @param {number} count - Number of logs to generate
 * @returns {array} Array of firewall log entries
 */
function generateFirewallLogs(appName = 'App1', action = 'Mixed', count = 5) {
  const logs = [];
  
  for (let i = 0; i < count; i++) {
    let logAction = action;
    if (action === 'Mixed') {
      logAction = Math.random() > 0.3 ? 'Allow' : 'Deny';
    }
    
    logs.push(generateFirewallLog(appName, logAction));
  }
  
  return logs;
}

/**
 * Generate logs for port scanning detection (outbound)
 * @param {string} sourceIp - Source IP to scan from
 * @returns {array} Array of logs simulating a port scan
 */
function generatePortScanLogs(sourceIp = '10.1.0.10') {
  const logs = [];
  
  // Simulate scanning many ports
  for (let port of [22, 80, 443, 445, 1433, 3306, 3389, 5432, 8080]) {
    logs.push({
      TimeGenerated: new Date().toISOString(),
      SourceIP: sourceIp,
      DestinationIP: `203.0.113.${Math.floor(Math.random() * 255)}`,
      DestinationPort: port,
      Protocol: 'TCP',
      Fqdn: 'unknown.external',
      Action: 'Deny',
      BytesSent: 40,
      BytesReceived: 0,
      ThreatIndicator: 'SuspiciousScanning',
      AppName: 'Unknown',
      TrafficType: 'Outbound',
      Message: `Deny TCP from ${sourceIp} to unknown:${port} - Multiple port attempts detected`,
      RawData: JSON.stringify({
        SourceIP: sourceIp,
        DestinationPort: port,
        ThreatIndicator: 'SuspiciousScanning',
        TrafficType: 'Outbound',
        EventType: 'PortScan'
      })
    });
  }
  
  return logs;
}

// ============================================================================
// INBOUND TRAFFIC FUNCTIONS
// ============================================================================

/**
 * Generate inbound traffic log (external source to internal destination)
 * Useful for testing domain-based DCR filtering (route by destination domain)
 * @param {string} appName - 'App1' or 'App2'
 * @param {string} specificDomain - Optional specific domain to target
 * @returns {object} Inbound firewall log entry
 */
function generateInboundLog(appName = 'App1', specificDomain = null) {
  const config = APP_CONFIGS[appName] || APP_CONFIGS['App1'];
  
  // External source (inbound from internet)
  const sourceIp = `203.0.113.${Math.floor(Math.random() * 255)}`;
  
  // Internal destination (app server)
  const destIp = config.sourceIps[Math.floor(Math.random() * config.sourceIps.length)];
  
  // Select FQDN (either specific or random from app config)
  const fqdn = specificDomain || config.fqdns[Math.floor(Math.random() * config.fqdns.length)];
  
  // Determine port based on FQDN
  let destinationPort = 443; // Default HTTPS
  if (fqdn.includes('db') || fqdn.includes('internal')) {
    destinationPort = config.destinationPorts[Math.floor(Math.random() * config.destinationPorts.length)];
  } else if (fqdn.includes('cache')) {
    destinationPort = 6379;
  }
  
  // Protocol
  const protocol = 'TCP';
  
  // Action - most inbound is allowed, occasional blocks for threats
  const action = Math.random() > 0.1 ? 'Allow' : 'Deny';
  
  // Threat indicator for denied inbound
  let threatIndicator = null;
  if (action === 'Deny' && Math.random() > 0.5) {
    threatIndicator = ['GeoBlocked', 'ReputationBlock', 'WAF-Blocked', 'RateLimited'][Math.floor(Math.random() * 4)];
  }
  
  // Bytes
  const bytesSent = Math.floor(Math.random() * 500000);
  const bytesReceived = Math.floor(Math.random() * 1000000);
  
  const message = `${action} INBOUND ${protocol} from ${sourceIp} to ${destIp}:${destinationPort} (${fqdn})${threatIndicator ? ` [${threatIndicator}]` : ''}`;
  
  return {
    TimeGenerated: new Date().toISOString(),
    SourceIP: sourceIp,
    DestinationIP: destIp,
    DestinationPort: destinationPort,
    Protocol: protocol,
    Fqdn: fqdn,
    Action: action,
    BytesSent: bytesSent,
    BytesReceived: bytesReceived,
    ThreatIndicator: threatIndicator,
    AppName: appName,
    TrafficType: 'Inbound',
    Message: message,
    RawData: JSON.stringify({
      SourceIP: sourceIp,
      DestinationIP: destIp,
      DestinationPort: destinationPort,
      Protocol: protocol,
      Fqdn: fqdn,
      Action: action,
      TrafficType: 'Inbound',
      ThreatIndicator: threatIndicator
    })
  };
}

/**
 * Generate multiple inbound logs
 * @param {string} appName - 'App1' or 'App2'
 * @param {string} action - 'Allow', 'Deny', or 'Mixed'
 * @param {number} count - Number of logs
 * @returns {array} Array of inbound logs
 */
function generateInboundLogs(appName = 'App1', action = 'Mixed', count = 5) {
  const logs = [];
  for (let i = 0; i < count; i++) {
    const log = generateInboundLog(appName);
    // Override action if specific action requested
    if (action !== 'Mixed') {
      log.Action = action;
      log.Message = log.Message.replace(/^(Allow|Deny)/, action);
      // Clear threat indicator for Allow actions
      if (action === 'Allow') {
        log.ThreatIndicator = null;
      }
    }
    logs.push(log);
  }
  return logs;
}

/**
 * Generate inbound logs for a specific domain
 * Useful for testing domain-based DCR filtering
 * Example: Route all traffic to api.example.com to App1_Inbound_API_CL table
 * @param {string} appName - 'App1' or 'App2'
 * @param {string} domain - Specific domain to target
 * @param {number} count - Number of logs
 * @returns {array} Array of inbound logs for specific domain
 */
function generateInboundLogsByDomain(appName = 'App1', domain = null, count = 5) {
  const config = APP_CONFIGS[appName] || APP_CONFIGS['App1'];
  
  // Use provided domain or select random from app's domains
  const targetDomain = domain || config.fqdns[Math.floor(Math.random() * config.fqdns.length)];
  
  const logs = [];
  for (let i = 0; i < count; i++) {
    logs.push(generateInboundLog(appName, targetDomain));
  }
  return logs;
}

/**
 * Generate realistic inbound scenario
 * Mix of API calls, database connections, and security events
 * Demonstrates domain-based filtering: different domains to different tables
 * @param {string} appName - 'App1' or 'App2'
 * @returns {array} Array of mixed inbound logs
 */
function generateInboundScenario(appName = 'App1') {
  const config = APP_CONFIGS[appName] || APP_CONFIGS['App1'];
  const logs = [];
  
  // Normal API traffic - should go to api.example.com table
  for (let i = 0; i < 3; i++) {
    logs.push(generateInboundLog(appName, config.fqdns[0]));
  }
  
  // Database connections - should go to db.internal.com table
  for (let i = 0; i < 2; i++) {
    logs.push(generateInboundLog(appName, config.fqdns[1]));
  }
  
  // Cache service - should go to cache.local table
  logs.push(generateInboundLog(appName, config.fqdns[2]));
  
  // Some security blocks - domain-based routing still applies
  for (let i = 0; i < 1; i++) {
    const log = generateInboundLog(appName, config.fqdns[0]);
    log.Action = 'Deny';
    log.ThreatIndicator = 'WAF-Blocked';
    log.Message = `Deny INBOUND from ${log.SourceIP} to ${log.DestinationIP}:${log.DestinationPort} [WAF-Blocked]`;
    logs.push(log);
  }
  
  return logs;
}

module.exports = {
  // Outbound functions
  generateFirewallLog,
  generateFirewallLogs,
  generatePortScanLogs,
  
  // Inbound functions
  generateInboundLog,
  generateInboundLogs,
  generateInboundLogsByDomain,
  generateInboundScenario,
  
  // Config
  APP_CONFIGS
};
