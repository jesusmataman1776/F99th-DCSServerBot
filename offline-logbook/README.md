# F99th Offline Logbook Sync (OLS) — v0.1 development preview

Status: Amber — staging only (2026-12-05). Not a production release. Operational testing paused pending a future maintenance window; date not yet scheduled.

## Components
- `F99thOfflineLogbook.lua`: independent DCS server hook candidate that captures selected mission/player/game events to local JSONL with UTC timestamps and unique event IDs. Do not install in active Hooks yet.
- `sync_prototype.py`: SQLite durable queue, SHA-256 payload validation, retry-safe transfer contract and PostgreSQL event receipt prototype. Default execution refuses production transfer.

## Verified
- Mock Lua runtime: seven sequential unique events, pilot identification, takeoff and landing, local readback.
- Python self-test: persistent queue after restart, incomplete line handling, outage, lost acknowledgment, duplicate suppression and original timestamp preservation with simulated SQLite receiver.
- PostgreSQL connectivity from Pennsylvania: temporary-table transaction retry, unique event IDs and original timestamp retention. Temporary-table test did not execute the production receiver or modify persistent schema.

## Run prototype self-test
`python sync_prototype.py --self-test`

## Remaining work
- Test hook with actual DCS flight events, dynamic slots and multicrew; verify access controls for UCIDs, retention, disk capacity and failure monitoring.
- Design least-privilege PostgreSQL receipt schema and transactional synchronization worker, verify actual commit/reconnect behavior.
- Reconcile receipt events with existing bot commits; reconstruct historical mission/sortie state and original times without counting a flight event twice. The raw receipt ledger does not update the existing statistics table.
- Test outage and recovery end-to-end on isolated data, verify hours/kills/landings, then deploy in controlled maintenance with rollback.
- Do not replay raw events directly to live statistics; existing bot updates are state dependent and may already have been committed.

## Operational acceptance test notes
- Use at least one human pilot on Pennsylvania; two are preferred for concurrent event validation.
- Record takeoff before a simulated Georgia database connectivity outage, then flight time, weapons employment and landings during the outage.
- Restore connectivity and verify recovered pilot records, original timestamps, flight hours, kills and landings against independently recorded results. Verify that retries do not create duplicates.
- Use isolated test data; keep production synchronization disabled until end-to-end acceptance criteria are met and controlled deployment is authorized.

No production hook, scheduled service, database schema change or release was activated during the development tests.
