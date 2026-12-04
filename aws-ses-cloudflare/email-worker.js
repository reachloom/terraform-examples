// Cloudflare Email Worker for the mailbox Reachloom sends from, for domains that receive mail with Cloudflare
// Email Routing. It forwards the email to your inbox first, then posts the raw email to the Reachloom incoming webhook.
// https://docs.reachloom.app/publishing/incoming-webhooks

// The Standard Webhooks signature (standardwebhooks.com) over "id.timestamp.body".
async function signedHeaders(secret, id, body) {
  const timestamp = Math.floor(Date.now() / 1000);
  const keyBytes = Uint8Array.from(atob(secret.replace(/^whsec_/, '')), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey('raw', keyBytes, { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  const prefix = new TextEncoder().encode(`${id}.${timestamp}.`);
  const signed = new Uint8Array(prefix.length + body.length);
  signed.set(prefix);
  signed.set(body, prefix.length);
  const signature = btoa(String.fromCharCode(...new Uint8Array(await crypto.subtle.sign('HMAC', key, signed))));
  return { 'webhook-id': id, 'webhook-timestamp': String(timestamp), 'webhook-signature': `v1,${signature}` };
}

// The same email gets the same id, so Reachloom can drop duplicates.
async function idOf(body) {
  const hash = new Uint8Array(await crypto.subtle.digest('SHA-256', body));
  return `cf_${[...hash].map((b) => b.toString(16).padStart(2, '0')).join('').slice(0, 40)}`;
}

export default {
  async email(message, env) {
    const body = new Uint8Array(await new Response(message.raw).arrayBuffer());

    // The inbox comes first: a Reachloom problem must never lose or bounce an email.
    await message.forward(env.FORWARD_TO);

    const id = await idOf(body);
    for (let attempt = 1; attempt <= 3; attempt++) {
      try {
        const res = await fetch(env.REACHLOOM_WEBHOOK_URL, {
          method: 'POST',
          body,
          headers: { 'content-type': 'message/rfc822', ...(await signedHeaders(env.REACHLOOM_SECRET, id, body)) },
        });
        if (res.ok) return;
        console.error(`Reachloom answered ${res.status} for ${id} (attempt ${attempt})`);
        if (res.status !== 429 && res.status < 500) return;
      } catch (error) {
        console.error(`Reachloom request failed for ${id} (attempt ${attempt}): ${error}`);
      }
      await new Promise((resolve) => setTimeout(resolve, attempt * 2000));
    }
  },
};
