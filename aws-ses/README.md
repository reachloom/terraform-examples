# Amazon SES

Connects a mailbox that sends and receives with Amazon SES to the Reachloom [incoming webhook](https://docs.reachloom.app/publishing/incoming-webhooks). Everything runs in your AWS account:

- **Sending:** Reachloom → SES over SMTP.
- **Replies:** SES receipt rule → S3 → a Lambda function → Reachloom.
- **Delivery notifications:** SES → SNS → the same function → Reachloom.

The MX record of your mail domain must point to SES, so **all mail for that name goes to SES**. Use a subdomain such as `mail.example.com` if your domain already has mailboxes. You get no copy in another inbox. If your domain receives mail with Cloudflare Email Routing and you want to keep that, use [aws-ses-cloudflare](../aws-ses-cloudflare/).

## Before you start

- Terraform 1.3 or newer.
- The mail domain verified in SES, with production access, and SES SMTP credentials.
- A [region where SES receives email](https://docs.aws.amazon.com/general/latest/gr/ses.html).
- AWS credentials in your shell.
- Check for an active receipt rule set: `aws ses describe-active-receipt-rule-set --region <region>`. If there is one, put its name in `rule_set_name`. **If you leave it empty, the new set replaces it and its rules stop working.**

## Set up

1. In Reachloom, open **Settings → Mailbox → Connect mailbox → Other (SMTP)**, choose **Amazon SES (sending)**, then **Incoming webhook** and **Amazon SES**. Copy the webhook address and the signing secret. The secret is shown once.
2. Add your values:
   ```sh
   cp terraform.tfvars.example terraform.tfvars
   export TF_VAR_reachloom_secret='whsec_...'
   ```
3. Apply:
   ```sh
   terraform init
   terraform apply
   ```
4. If you left `route53_zone_id` empty, add the MX record from the `mx_record` output at your DNS provider.
5. If you left `configuration_set_name` empty, make the new set the default of your SES identity. Use the address identity instead of the domain if you verified the address too:
   ```sh
   aws sesv2 put-email-identity-configuration-set-attributes \
     --region <region> --email-identity mail.example.com --configuration-set-name reachloom
   ```
6. In Reachloom, choose **Send test email**. It must come back to Reachloom.

## Good to know

- Only mail for `mailbox_address` is received. Mail for other addresses on that domain is refused.
- Received mail stays in the bucket for `mail_retention_days` (14), then it is deleted.
- `terraform destroy` fails while the bucket still has mail. Empty the bucket first.
- `smtp_user_name` matters if other apps send through the same configuration set. A wrong name means no delivery events reach Reachloom.
- The signing secret is stored in the Terraform state. Keep the state private.
- `aws-ses-lambda.mjs` is a copy of [the function Reachloom publishes](https://my.reachloom.app/integrations/aws-ses-lambda.mjs).

## If something fails

| What you see | Check |
| --- | --- |
| Nothing in the bucket | The MX record and the active rule set |
| Mail in the bucket but not in Reachloom | The Lambda log. `401` means a wrong secret |
| Sent mail never shows as delivered | `smtp_user_name`, the default configuration set and the Lambda log |
