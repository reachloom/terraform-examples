<p align="center">
  <a href="https://reachloom.app"><img src="https://docs.reachloom.app/logo.svg" width="96" height="96" alt="Reachloom logo"></a>
</p>

<h1 align="center">Reachloom Terraform examples</h1>

<p align="center">Connect your own email infrastructure to <a href="https://reachloom.app">Reachloom</a><br>with a few variables and one <code>terraform apply</code>.</p>

<p align="center">
  <a href="https://docs.reachloom.app/publishing/"><strong>Email guides</strong></a> ·
  <a href="https://reachloom.app">Website</a> ·
  <a href="https://my.reachloom.app">Open the app</a> ·
  <a href="https://github.com/reachloom/terraform-examples/issues">Get help</a>
</p>

## What is Reachloom?

Reachloom helps you find pages that fit your product, write to the people behind them, and follow every reply until you get the link. You can send from your own mail service. These examples set up the parts that bring replies and delivery results back to Reachloom.

## Examples

| Example | Sending | Replies | Delivery notifications |
| --- | --- | --- | --- |
| [**aws-ses**](aws-ses/) | Amazon SES (SMTP) | SES email receiving → S3 → Lambda | SES → SNS → Lambda |
| [**aws-ses-cloudflare**](aws-ses-cloudflare/) | Amazon SES (SMTP) | Cloudflare Email Routing and an Email Worker | SES → SNS → Lambda |
| [**cloudflare-forwarding**](cloudflare-forwarding/) | Any SMTP service | Cloudflare Email Routing to your Reachloom forwarding address | Not included |

## How `aws-ses` works

```mermaid
flowchart LR
  R[Reachloom] -- SMTP --> SES[Amazon SES]
  SES --> P((Recipient))
  SES -- delivery events --> SNS[SNS] --> L[Lambda]
  P -- reply --> IN[SES receiving] --> S3[S3] --> L
  L -- signed webhook --> R
```

Everything runs in AWS. The MX record of your mail domain points to SES, so use a subdomain if the domain already has mailboxes.

## How `aws-ses-cloudflare` works

```mermaid
flowchart LR
  R[Reachloom] -- SMTP --> SES[Amazon SES]
  SES --> P((Recipient))
  SES -- delivery events --> SNS[SNS] --> L[Lambda] -- signed webhook --> R
  P -- reply --> CF[Cloudflare Email Routing] --> W[Email Worker] -- signed webhook --> R
  W -- copy --> I[Your inbox]
```

Your MX records stay the same, every webhook request is signed, and your inbox still gets each email.

## Quick start

```sh
git clone https://github.com/reachloom/terraform-examples.git
cd terraform-examples/aws-ses
cp terraform.tfvars.example terraform.tfvars   # add your values
export TF_VAR_reachloom_secret='whsec_...'     # from Settings > Mailbox
terraform init
terraform apply
```

For another example, change the folder. Read the [example's README](aws-ses/README.md) first. It lists what you need, and the steps before and after `apply`.

> [!NOTE]
> These are examples. Read the plan before you apply it. The resources run in your own AWS and Cloudflare accounts, and their costs are yours.

## Learn more

- [Set up Amazon SES](https://docs.reachloom.app/publishing/amazon-ses/)
- [Set up Cloudflare Email Routing](https://docs.reachloom.app/publishing/cloudflare-email-routing/)
- [Incoming webhooks](https://docs.reachloom.app/publishing/incoming-webhooks/)
- [Agent skills for Reachloom](https://github.com/reachloom/agent-skills): once your email works, let your AI agent set up the workspace and campaign brief

## Found a problem?

[Open an issue](https://github.com/reachloom/terraform-examples/issues) or send a pull request. Please do not put secrets, webhook addresses or email addresses in an issue. For private questions, write to [hello@reachloom.app](mailto:hello@reachloom.app).
