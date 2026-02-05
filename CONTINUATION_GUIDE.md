# Continuation Guide: Firewall Export via Event Hub

## Current Status
- Phase 1 deployment succeeds (core infra, LAWs, Event Hub namespace, data exports).
- Phase 2 fails because Event Hub data imports require Log Analytics SKU `LACluster` or `CapacityReservation`.
- The Event Hub-to-LAW DCR was simplified to match the Microsoft template (`dataImports.eventHub`), but the SKU requirement blocks ingestion.

## What Was Implemented
- Primary LAW receives basic + firewall logs from App1 and App2 via DCRs.
- Firewall logs only are exported from primary LAW to Event Hub `firewall-bridge`.
- Management LAW exists to receive firewall logs (blocked until SKU change).
- Management LAW exports firewall logs to Event Hub `firewall-siem` for SIEM integration.
- Two-phase deployment in `deploy.sh` to allow workspace table activation.
- BCP318 warnings suppressed where conditional DCR references remain.

## Why We Stopped
- Event Hub data imports into Log Analytics require a premium workspace SKU.
- Current management LAW is `PerGB2018`, which blocks the DCR import.

## Next Steps (Pick One)
1) Upgrade management LAW SKU to `CapacityReservation` or `LACluster` and retry phase 2.
2) Remove the Event Hub-to-LAW DCR and keep the Event Hub export only (SIEM consumes from Event Hub directly).

## Files to Review
- main.bicep: DCRs, Event Hub exports, management LAW.
- deploy.sh: Two-phase deployment with retries.
- README.md and FIREWALL_TESTING_GUIDE.md: Updated architecture and verification steps.

## Helpful Commands
- Deploy phase 1 only:
  ./deploy.sh (then cancel before phase 2)
- Manual phase 2:
  az deployment group create --resource-group rg-dcr-demo --template-file main.bicep --parameters deployDcrs=true

## Context for Next AI Agent
This repo implements a firewall-only export path from primary LAW to Event Hub, with a blocked Event Hub-to-management LAW import due to workspace SKU limits. The last failure was:
- "Event Hub data imports are only available with 'LACluster' and 'CapacityReservation' SKUs of Log Analytics workspace."

Reminder: An AI agent can ingest this file and pick up the same tasks with the full context above.
