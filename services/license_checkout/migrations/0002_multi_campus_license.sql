CREATE TABLE license_orders_v2 (
    session_id TEXT PRIMARY KEY NOT NULL,
    license_id TEXT UNIQUE NOT NULL,
    licensee TEXT NOT NULL,
    email TEXT NOT NULL,
    tier TEXT NOT NULL CHECK (tier IN ('church', 'multi_campus', 'supporter')),
    issued_at TEXT NOT NULL,
    license_key TEXT NOT NULL,
    email_sent_at INTEGER,
    email_lease TEXT,
    email_lease_until INTEGER
);

INSERT INTO license_orders_v2
    (session_id, license_id, licensee, email, tier, issued_at, license_key,
     email_sent_at, email_lease, email_lease_until)
SELECT session_id, license_id, licensee, email, tier, issued_at, license_key,
       email_sent_at, email_lease, email_lease_until
FROM license_orders;

DROP TABLE license_orders;

ALTER TABLE license_orders_v2 RENAME TO license_orders;
