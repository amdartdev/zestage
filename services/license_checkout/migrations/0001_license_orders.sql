CREATE TABLE license_orders (
    session_id TEXT PRIMARY KEY NOT NULL,
    license_id TEXT UNIQUE NOT NULL,
    licensee TEXT NOT NULL,
    email TEXT NOT NULL,
    tier TEXT NOT NULL CHECK (tier IN ('church', 'supporter')),
    issued_at TEXT NOT NULL,
    license_key TEXT NOT NULL,
    email_sent_at INTEGER,
    email_lease TEXT,
    email_lease_until INTEGER
);
