# Cloudflare Email Routing to a Reachloom address

Forwards the replies of one address on your domain to your mailbox's [Reachloom forwarding address](https://docs.reachloom.app/publishing/email-forwarding):

- **Sending:** Reachloom → your SMTP service.
- **Replies:** Cloudflare Email Routing → your Reachloom forwarding address.

There is no Worker, no webhook and no signing secret. Use it when your domain is on Cloudflare and you have no inbox for the address.

If you want a copy of every email in another inbox too, use an Email Worker instead, as in [aws-ses-cloudflare](../aws-ses-cloudflare/).

## Before you start

- Terraform 1.3 or newer.
- An SMTP service that can send as your address.
- The domain on Cloudflare with Email Routing enabled. Email Routing uses Cloudflare's MX records: if the domain already has mailboxes, such as Google Workspace or Microsoft 365, enabling it can stop them from receiving.
- `CLOUDFLARE_API_TOKEN` with **Zone: Read**, **Email Routing Rules: Edit** and **Email Routing Addresses: Edit**.
- No Email Routing rule for the address yet.

## Set up

1. In Reachloom, open **Settings → Mailbox → Connect mailbox → Other (SMTP)**, choose **Incoming webhook**, then **Reachloom forwarding address**. Copy the address that starts with `in-`.
2. Add your values:
   ```sh
   cp terraform.tfvars.example terraform.tfvars
   export TF_VAR_reachloom_address='in-...@reachloom.app'
   ```
3. Add the forwarding address as a destination. Cloudflare sends a confirmation email to it:
   ```sh
   terraform init
   terraform apply -target=cloudflare_email_routing_address.reachloom
   ```
4. Open your Reachloom **Inbox**, open the email from Cloudflare and confirm the address.
5. Create the routing rule:
   ```sh
   terraform apply
   ```
6. Send an email to your address from a different account. It should appear in the Reachloom Inbox.

Terraform keeps the forwarding address in its state. Keep the state private: anyone who knows the address can send mail into your Inbox.

## Remove it

`terraform destroy`. Your address stops forwarding, and replies no longer reach Reachloom.
