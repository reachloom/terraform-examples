// Reachloom: AWS Lambda for Amazon SES (Node.js 20 or newer). One function handles both:
//   - received email: SES receipt rule → S3 → this function (S3 "ObjectCreated" trigger)
//   - delivery notifications: SES event publishing or feedback notifications → SNS → this function
//
// Environment variables:
//   REACHLOOM_WEBHOOK_URL   the webhook address shown by Reachloom
//   REACHLOOM_SECRET        the signing secret, starts with whsec_
//
// The function needs s3:GetObject on the mail bucket. Give it a dead-letter queue or an on-failure destination:
// it throws when Reachloom does not accept something, and Lambda then retries it.

import { createHash, createHmac } from 'node:crypto';

// The Standard Webhooks signature (standardwebhooks.com) over "id.timestamp.body".
export function signedHeaders(secret, id, body, now = Date.now()) {
  const timestamp = Math.floor(now / 1000);
  const key = Buffer.from(secret.replace(/^whsec_/, ''), 'base64');
  const signature = createHmac('sha256', key).update(`${id}.${timestamp}.`).update(body).digest('base64');
  return { 'webhook-id': id, 'webhook-timestamp': String(timestamp), 'webhook-signature': `v1,${signature}` };
}

const idOf = (...parts) => `ses_${createHash('sha256').update(parts.join('\n')).digest('hex').slice(0, 40)}`;

async function post(id, contentType, body, send = fetch) {
  const res = await send(process.env.REACHLOOM_WEBHOOK_URL, {
    method: 'POST', body,
    headers: { 'content-type': contentType, ...signedHeaders(process.env.REACHLOOM_SECRET, id, body) },
  });
  if (!res.ok) throw new Error(`Reachloom answered ${res.status}`);
}

// What SES calls it → what Reachloom calls it.
function typeOf(notification) {
  const kind = notification.eventType || notification.notificationType;
  if (kind === 'Delivery') return 'email.delivered';
  if (kind === 'Bounce') return notification.bounce?.bounceType === 'Permanent' ? 'email.bounced' : 'email.soft_bounced';
  if (kind === 'Complaint') return 'email.complained';
  if (kind === 'Reject') return 'email.rejected';
  if (kind === 'DeliveryDelay') return 'email.delayed';
  return null;
}

/** One event per recipient. Opens, clicks and sends are ignored. */
export function deliveryEvents(notification) {
  const type = typeOf(notification);
  const messageId = notification.mail?.messageId;
  if (!type || !messageId) return [];
  const detail = notification.bounce || notification.complaint || notification.delivery || notification.deliveryDelay || {};
  const listed = notification.bounce?.bouncedRecipients || notification.complaint?.complainedRecipients || notification.deliveryDelay?.delayedRecipients;
  const recipients = listed ? listed.map((r) => ({ email: r.emailAddress, reason: r.diagnosticCode })) : (notification.delivery?.recipients || notification.mail?.destination || []).map((email) => ({ email }));
  return recipients.map(({ email, reason }) => ({
    type,
    data: {
      messageId, recipient: email.replace(/^.*<([^>]+)>$/, '$1'), timestamp: detail.timestamp,
      reason: reason || notification.reject?.reason || notification.complaint?.complaintFeedbackType || undefined,
    },
  }));
}

async function readObject(bucket, key) {
  const { S3Client, GetObjectCommand } = await import('@aws-sdk/client-s3');
  const object = await new S3Client({}).send(new GetObjectCommand({ Bucket: bucket, Key: key }));
  return Buffer.from(await object.Body.transformToByteArray());
}

export async function handle(event, { send = fetch, read = readObject } = {}) {
  for (const record of event.Records || []) {
    if (record.s3) {
      const bucket = record.s3.bucket.name;
      const key = decodeURIComponent(record.s3.object.key.replace(/\+/g, ' '));
      // SES writes this empty note when a rule is set up.
      if (key.endsWith('AMAZON_SES_SETUP_NOTIFICATION')) continue;
      await post(idOf(bucket, key), 'message/rfc822', await read(bucket, key), send);
    } else if (record.Sns) {
      const events = deliveryEvents(JSON.parse(record.Sns.Message));
      for (const [i, e] of events.entries()) await post(idOf(record.Sns.MessageId, String(i)), 'application/json', Buffer.from(JSON.stringify(e)), send);
    }
  }
}

export const handler = (event) => handle(event);
