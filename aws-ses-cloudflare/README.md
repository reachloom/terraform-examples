# Amazon SES with Cloudflare Email Routing

Connects a mailbox that sends with Amazon SES to the Reachloom [incoming webhook](https://docs.reachloom.app/publishing/incoming-webhooks):

- **Sending:** Reachloom → SES over SMTP.
- **Delivery notifications:** SES → SNS → a Lambda function → Reachloom.
- **Replies:** Cloudflare Email Routing → an Email Worker → your inbox and Reachloom.

Use it when your domain receives mail with Cloudflare Email Routing. Your MX records do not change. It does not set up SES email receiving or S3. If you do not use Cloudflare, use [aws-ses](../aws-ses/).

## Before you start

- Terraform 1.3 or newer.
- A domain verified in SES, with production access, and SES SMTP credentials.
- The domain on Cloudflare with Email Routing enabled, and a verified destination address.
- AWS credentials in your shell, and `CLOUDFLARE_API_TOKEN` with **Zone: Read**, **Email Routing Rules: Edit** and **Workers Scripts: Edit**.

## Set up

1. In Reachloom, open **Settings → Mailbox → Connect mailbox → Other (SMTP)**, choose **Amazon SES (sending)**, then **Incoming webhook** and **Amazon SES**. Copy the webhook address and the signing secret. The secret is shown once.
2. Add your values:
   ```sh
   cp terraform.tfvars.example terraform.tfvars
   export TF_VAR_reachloom_secret='whsec_...'
   ```
3. If `mailbox_address` already has a routing rule, import it first, so Terraform changes it instead of making a second one:
   ```sh
   terraform init
   terraform import cloudflare_email_routing_rule.reachloom '<zone_id>/<rule_id>'
   ```
4. Apply:
   ```sh
   terraform init
   terraform apply
   ```
5. If you left `configuration_set_name` empty, make the new set the default of your SES identity. Use the address identity instead of the domain if you verified the address too:
   ```sh
   aws sesv2 put-email-identity-configuration-set-attributes \
     --region <region> --email-identity example.com --configuration-set-name reachloom
   ```
6. In Reachloom, choose **Send test email**. It must arrive in Reachloom and in your inbox.

## Good to know

- Every email to `mailbox_address` goes to Reachloom, not only replies.
- Your inbox gets the email first. If Reachloom cannot take it, the Worker tries three times and logs the error.
- `smtp_user_name` matters if other apps send through the same configuration set. A wrong name means no delivery events reach Reachloom.
- The signing secret is stored in the Terraform state. Keep the state private.
- `aws-ses-lambda.mjs` is a copy of [the function Reachloom publishes](https://my.reachloom.app/integrations/aws-ses-lambda.mjs).

## If something fails

| What you see | Check |
| --- | --- |
| Email in your inbox but not in Reachloom | The Worker logs. `401` means a wrong secret |
| No email at all | Email Routing is enabled and the rule is on. Check the SMTP details too |
| Sent mail never shows as delivered | `smtp_user_name`, the default configuration set and the Lambda log |
