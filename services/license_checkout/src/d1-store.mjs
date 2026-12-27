const orderSelectColumns = `
  session_id AS sessionId, license_id AS licenseId, licensee,
  email, tier, issued_at AS issuedAt, license_key AS licenseKey,
  email_sent_at AS emailSentAt, revoked_at AS revokedAt,
  revoked_reason AS revokedReason, revoked_ref AS revokedRef
`;

export class D1OrderStore {
  constructor(db) {
    this.db = db;
  }

  async get(sessionId) {
    return this.db.prepare(
      `SELECT ${orderSelectColumns}
       FROM license_orders WHERE session_id = ?`,
    ).bind(sessionId).first();
  }

  async getByLicenseId(licenseId) {
    return this.db.prepare(
      `SELECT ${orderSelectColumns}
       FROM license_orders WHERE license_id = ?`,
    ).bind(licenseId).first();
  }

  async findLicensee(email, tier) {
    const row = await this.db.prepare(
      `SELECT licensee FROM license_orders
       WHERE email = ? AND tier = ?
       ORDER BY issued_at DESC LIMIT 1`,
    ).bind(email, tier).first();
    return row?.licensee ?? null;
  }

  async insertIfAbsent(order) {
    await this.db.prepare(
      `INSERT INTO license_orders
           (session_id, license_id, licensee, email, tier, issued_at, license_key)
       VALUES (?, ?, ?, ?, ?, ?, ?)
       ON CONFLICT(session_id) DO NOTHING`,
    ).bind(
      order.sessionId, order.licenseId, order.licensee, order.email,
      order.tier, order.issuedAt, order.licenseKey,
    ).run();
  }

  async claimEmail(sessionId, lease, now, expiresAt) {
    const result = await this.db.prepare(
      `UPDATE license_orders SET email_lease = ?, email_lease_until = ?
       WHERE session_id = ? AND email_sent_at IS NULL AND revoked_at IS NULL
         AND (email_lease_until IS NULL OR email_lease_until <= ?)`,
    ).bind(lease, expiresAt, sessionId, now).run();
    return result.meta.changes === 1;
  }

  async markEmailSent(sessionId, lease, sentAt) {
    const result = await this.db.prepare(
      `UPDATE license_orders
       SET email_sent_at = ?, email_lease = NULL, email_lease_until = NULL
       WHERE session_id = ? AND email_lease = ? AND email_sent_at IS NULL`,
    ).bind(sentAt, sessionId, lease).run();
    if (result.meta.changes !== 1) throw new Error('Could not record email delivery.');
  }

  async releaseEmail(sessionId, lease) {
    await this.db.prepare(
      `UPDATE license_orders SET email_lease = NULL, email_lease_until = NULL
       WHERE session_id = ? AND email_lease = ?`,
    ).bind(sessionId, lease).run();
  }

  async revokeBySessionId(sessionId, { revokedAt, reason, ref }) {
    const existing = await this.get(sessionId);
    if (!existing) return { outcome: 'not-found', record: null };
    if (existing.revokedAt != null) return { outcome: 'already-revoked', record: existing };

    const result = await this.db.prepare(
      `UPDATE license_orders
       SET revoked_at = ?, revoked_reason = ?, revoked_ref = ?,
           email_lease = NULL, email_lease_until = NULL
       WHERE session_id = ? AND revoked_at IS NULL`,
    ).bind(revokedAt, reason ?? null, ref ?? null, sessionId).run();
    const updated = await this.get(sessionId);
    return {
      outcome: result.meta.changes === 1 ? 'revoked' : 'already-revoked',
      record: updated,
    };
  }

  async revokeByLicenseId(licenseId, { revokedAt, reason, ref }) {
    const existing = await this.getByLicenseId(licenseId);
    if (!existing) return { outcome: 'not-found', record: null };
    if (existing.revokedAt != null) return { outcome: 'already-revoked', record: existing };

    const result = await this.db.prepare(
      `UPDATE license_orders
       SET revoked_at = ?, revoked_reason = ?, revoked_ref = ?,
           email_lease = NULL, email_lease_until = NULL
       WHERE license_id = ? AND revoked_at IS NULL`,
    ).bind(revokedAt, reason ?? null, ref ?? null, licenseId).run();
    const updated = await this.getByLicenseId(licenseId);
    return {
      outcome: result.meta.changes === 1 ? 'revoked' : 'already-revoked',
      record: updated,
    };
  }
}
