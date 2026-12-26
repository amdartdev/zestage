ALTER TABLE license_orders ADD COLUMN revoked_at INTEGER;
ALTER TABLE license_orders ADD COLUMN revoked_reason TEXT;
ALTER TABLE license_orders ADD COLUMN revoked_ref TEXT;
