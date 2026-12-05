"""Staged offline journal transfer; never modifies DCSServerBot statistics."""
import sqlite3, json, hashlib, time
from pathlib import Path

SCHEMA = """CREATE TABLE IF NOT EXISTS offline_events (
 event_id TEXT PRIMARY KEY, digest TEXT NOT NULL, payload TEXT NOT NULL,
 sent INTEGER NOT NULL DEFAULT 0)"""
PG_SCHEMA = """CREATE TABLE IF NOT EXISTS f99th_offline.events (
 event_id TEXT PRIMARY KEY, digest TEXT NOT NULL, payload JSONB NOT NULL,
 received_at TIMESTAMPTZ NOT NULL DEFAULT now())"""

def canonical(event):
    if event.get("schema") != 1 or event.get("node") != "PennsyServer":
        raise ValueError("unexpected event schema or node")
    if not isinstance(event.get("utc_epoch"), int) or not isinstance(event.get("seq"), int):
        raise ValueError("invalid timestamp or sequence")
    eid = f"{event['node']}:{event['session']}:{event['seq']}"
    if event.get("event_id") != eid:
        raise ValueError("invalid event identity")
    payload = json.dumps(event, sort_keys=True, separators=(",",":"), ensure_ascii=True, allow_nan=False)
    return eid, hashlib.sha256(payload.encode()).hexdigest(), payload

def open_queue(path):
    db = sqlite3.connect(path)
    db.execute("PRAGMA journal_mode=WAL")
    db.execute("PRAGMA synchronous=FULL")
    db.execute(SCHEMA)
    return db

def ingest(db, directory):
    count = 0
    for path in sorted(Path(directory).glob("*.jsonl")):
        with path.open("rb") as stream:
            for line in stream:
                if not line.endswith(b"\n"):
                    break
                eid, digest, payload = canonical(json.loads(line))
                with db:
                    cur = db.execute("INSERT OR IGNORE INTO offline_events(event_id,digest,payload) VALUES(?,?,?)", (eid,digest,payload))
                    count += cur.rowcount
                    if db.execute("SELECT digest FROM offline_events WHERE event_id=?", (eid,)).fetchone()[0] != digest:
                        raise ValueError("conflicting event identity: "+eid)
    return count

def transfer(db, receiver, batch=100):
    pending = db.execute("SELECT event_id,digest,payload FROM offline_events WHERE sent=0 ORDER BY rowid LIMIT ?",(batch,)).fetchall()
    if not pending:
        return 0
    receiver(pending)  # must return only after durable commit; retry is safe
    with db:
        db.executemany("UPDATE offline_events SET sent=1 WHERE event_id=? AND digest=?", [(r[0],r[1]) for r in pending])
    return len(pending)

def postgres_receiver(dsn):
    import psycopg
    def receive(rows):
        # Assumes separate schema/table created and permission granted by administrator.
        with psycopg.connect(dsn, connect_timeout=5) as conn:
            with conn.cursor() as cur:
                for eid,digest,payload in rows:
                    cur.execute("INSERT INTO f99th_offline.events(event_id,digest,payload) VALUES(%s,%s,%s::jsonb) ON CONFLICT(event_id) DO NOTHING",(eid,digest,payload))
                    cur.execute("SELECT digest FROM f99th_offline.events WHERE event_id=%s",(eid,))
                    if cur.fetchone()[0] != digest:
                        raise ValueError("remote identity conflict: "+eid)
        # connection context commits before returning
    return receive

def selftest():
    from tempfile import TemporaryDirectory
    with TemporaryDirectory() as temp:
        root=Path(temp); log=root/"journal"; log.mkdir()
        events=[dict(schema=1,node="PennsyServer",session="test",seq=i,event_id=f"PennsyServer:test:{i}",utc_epoch=1700000000+i,kind="game_event",fields={"name":"takeoff" if i==1 else "landing"}) for i in (1,2)]
        (log/"test.jsonl").write_bytes(b"".join((json.dumps(e)+"\n").encode() for e in events)+b'{"partial":')
        db=open_queue(root/"queue.db")
        assert ingest(db,log)==2 and ingest(db,log)==0
        def unavailable(rows): raise ConnectionError("simulated outage")
        try: transfer(db,unavailable)
        except ConnectionError: pass
        else: raise AssertionError("expected simulated outage")
        assert db.execute("SELECT count(*) FROM offline_events WHERE sent=0").fetchone()[0]==2
        db.close(); db=open_queue(root/"queue.db")
        central=sqlite3.connect(root/"receiver.db"); central.execute(SCHEMA)
        def receiver(rows):
            with central:
                for r in rows:
                    central.execute("INSERT OR IGNORE INTO offline_events(event_id,digest,payload) VALUES(?,?,?)",r)
                    assert central.execute("SELECT digest FROM offline_events WHERE event_id=?",(r[0],)).fetchone()[0]==r[1]
        def ack_lost(rows):
            receiver(rows); raise ConnectionError("simulated lost acknowledgment")
        try: transfer(db,ack_lost)
        except ConnectionError: pass
        assert transfer(db,receiver)==2 and transfer(db,receiver)==0
        assert central.execute("SELECT count(*) FROM offline_events").fetchone()[0]==2
        assert [json.loads(r[0])["utc_epoch"] for r in central.execute("SELECT payload FROM offline_events ORDER BY rowid")]==[e["utc_epoch"] for e in events]
        db.close(); central.close()
    print("PASS: durable queue, restart, partial line, outage, lost acknowledgment, duplicate suppression, original timestamps; SQLite simulated receiver only.")

if __name__ == "__main__":
    import argparse
    parser=argparse.ArgumentParser()
    parser.add_argument("--self-test",action="store_true")
    args=parser.parse_args()
    if not args.self_test: parser.error("staging only; production transfer disabled")
    selftest()
