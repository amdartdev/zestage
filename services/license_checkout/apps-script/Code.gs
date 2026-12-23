// Deployed as a Google Apps Script web app, running as the owner's account.
// Set MAIL_RELAY_SECRET in Script Properties to the same secret as the Worker.
function jsonResponse_(ok) {
  return ContentService.createTextOutput(JSON.stringify({ ok: ok }))
    .setMimeType(ContentService.MimeType.JSON);
}

function sameToken_(left, right) {
  if (typeof left !== 'string' || typeof right !== 'string' ||
      left.length !== right.length) return false;
  var mismatch = 0;
  for (var i = 0; i < left.length; i++) {
    mismatch |= left.charCodeAt(i) ^ right.charCodeAt(i);
  }
  return mismatch === 0;
}

function verifyRequest_(envelope, secret) {
  if (!secret || secret.length < 32 || !Number.isInteger(envelope.timestamp) ||
      Math.abs(Math.floor(Date.now() / 1000) - envelope.timestamp) > 300 ||
      typeof envelope.payload !== 'string' ||
      !/^[A-Za-z0-9_-]+$/.test(envelope.payload) ||
      typeof envelope.signature !== 'string') return false;
  var bytes = Utilities.computeHmacSha256Signature(
    envelope.timestamp + '.' + envelope.payload, secret,
  );
  var signature = bytes.map(function(byte) {
    return (byte & 255).toString(16).padStart(2, '0');
  }).join('');
  return sameToken_(signature, envelope.signature);
}

function doPost(e) {
  var lock;
  try {
    var raw = e && e.postData && e.postData.contents;
    if (!raw || raw.length > 20000) return jsonResponse_(false);
    var properties = PropertiesService.getScriptProperties();
    var envelope = JSON.parse(raw);
    if (!verifyRequest_(envelope, properties.getProperty('MAIL_RELAY_SECRET'))) {
      return jsonResponse_(false);
    }
    var paddedPayload = envelope.payload +
      '='.repeat((4 - envelope.payload.length % 4) % 4);
    var payload = Utilities.newBlob(
      Utilities.base64DecodeWebSafe(paddedPayload),
    ).getDataAsString('UTF-8');
    var message = JSON.parse(payload);
    if (!/^ZST-[0-9A-F]{24}$/.test(message.id) ||
        typeof message.to !== 'string' ||
        !/^[^\s@,;]+@[^\s@,;]+\.[^\s@,;]+$/.test(message.to) ||
        message.subject !== 'Your Zestage license' ||
        typeof message.text !== 'string' || message.text.length > 8000 ||
        message.attachment.filename !== message.id + '.zlic' ||
        !/^ZESTAGE-LIC1\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\n$/.test(message.attachment.content)) {
      return jsonResponse_(false);
    }

    lock = LockService.getScriptLock();
    if (!lock.tryLock(5000)) return jsonResponse_(false);
    var marker = 'sent:' + message.id;
    if (properties.getProperty(marker)) return jsonResponse_(true);
    if (MailApp.getRemainingDailyQuota() < 1) return jsonResponse_(false);
    var cutoff = Date.now() - 7 * 24 * 60 * 60 * 1000;
    var saved = properties.getProperties();
    Object.keys(saved).forEach(function(name) {
      if (name.indexOf('sent:') === 0 && Number(saved[name]) < cutoff) {
        properties.deleteProperty(name);
      }
    });

    MailApp.sendEmail({
      to: message.to,
      subject: message.subject,
      body: message.text,
      name: 'Zestage Licensing',
      attachments: [Utilities.newBlob(
        message.attachment.content, 'application/octet-stream', message.attachment.filename,
      )],
    });
    properties.setProperty(marker, String(Date.now()));
    return jsonResponse_(true);
  } catch (_) {
    return jsonResponse_(false);
  } finally {
    if (lock && lock.hasLock()) lock.releaseLock();
  }
}
