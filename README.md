# Cloud Resume Challenge

My resume site, live at [omaralqinneh.me](https://omaralqinneh.me). It's a static page on S3 and CloudFront with a serverless visit counter. The AWS setup is code, and every push to `main` is scanned, tested and deployed by GitHub Actions.

[![Pipeline](https://github.com/qinneh-dev/cloud-resume-challenge/actions/workflows/pipeline.yml/badge.svg)](https://github.com/qinneh-dev/cloud-resume-challenge/actions/workflows/pipeline.yml)

## How it works

```mermaid
flowchart LR
    visitor([Visitor]) --> dns[Route 53] --> cdn[CloudFront + certificate]
    cdn -->|pages| s3[(S3, private)]
    cdn -->|/api/visitors| api[API Gateway] --> fn[Lambda] --> db[(DynamoDB)]
    fn -.-> cw[CloudWatch alarms] -.-> sns[SNS] -.-> me([Email to me])

    push([Push to main]) --> gha[GitHub Actions] -->|short-lived login, OIDC| role[IAM deploy role]
    role -->|Terraform apply| cdn
    role -->|upload| s3
```

A visit goes like this:

1. Route 53 points the domain at CloudFront. `www` redirects to the bare domain.
2. CloudFront serves the page from an S3 bucket that only this distribution can read.
3. The page sends a `POST` to `/api/visitors`. CloudFront passes it to API Gateway, which runs the Lambda.
4. The Lambda adds one to the total in DynamoDB and returns it. If anything fails, the page hides the counter and still works.

## Choices I made

| Choice | Why | What I didn't use |
| --- | --- | --- |
| GitHub signs in to AWS with OIDC | The login lasts an hour and there are no AWS keys to leak | Access keys saved in GitHub secrets |
| GitHub-hosted runners | Free for public repositories, and each run starts on a clean machine | My first version ran on an EC2 server that I had to pay for and patch |
| Site and API share one domain | No CORS, and no API address written into the page | Calling the API Gateway address directly |
| DynamoDB `ADD` | The database adds the visit in one step, so two visitors at once both count | Reading the number, adding one and saving it back |
| State in its own private bucket | Terraform state can hold sensitive values and must never sit next to public files | Keeping it in the website bucket |
| S3 lock file for the state | Two deploys can't write the state at the same time | A DynamoDB lock table, which Terraform has deprecated |
| CloudFormation for the first step | Terraform needs a bucket and a login before it can run | Creating them by hand |
| CloudWatch alarms | Nothing to run or patch | Prometheus and Grafana on a server |

## Security

- The deploy role trusts one repository and one branch. Pull requests get a separate role that can only read.
- The deploy role can only touch things named `resume-*`, the site's own DNS records, and its CloudFront and certificate actions.
- It can create a role for the Lambda, but only with a permissions boundary attached. That stops the pipeline from giving itself more access.
- The Lambda can update one table and write to one log. That's all.
- API Gateway accepts about 5 requests a second, which limits what a flood of fake visits could cost.
- Security headers only let the page load files from its own domain.
- The site stores one number. It doesn't save names, IP addresses or cookies.
- GitHub Actions are pinned to exact commits, and Dependabot suggests updates every month.

## Pipeline

| Step | Pull request | Push to `main` |
| --- | --- | --- |
| Lint and test the Lambda (Ruff, pytest, moto) | yes | yes |
| Build the site and print the PDF resume from the same page | yes | yes |
| Check Terraform and scan it with Checkov | yes | yes |
| Show what would change in AWS (`terraform plan`) | yes | |
| Apply Terraform, upload the site, clear the CloudFront cache | | yes |
| Test the live site | | yes |

Any new Checkov finding stops the pipeline. The checks I skip are listed with reasons in [.checkov.yaml](.checkov.yaml).

The last step opens the live page, the PDF, the redirects and a missing page, then counts one visit. So each deploy adds one to the total.

## Project structure

```text
bootstrap/account.yaml   One-time account setup: state bucket, DNS zone, GitHub login, roles
infrastructure/          Terraform for the site
  dns.tf                 Certificate and DNS records
  cloudfront.tf          CDN, security headers, www redirect
  storage.tf             Website bucket
  visitor_counter.tf     API Gateway, Lambda and DynamoDB
  monitoring.tf          Alarms and email alerts
  site.auto.tfvars       Settings: domain, Region, email, starting count
backend/                 Lambda function and its tests
website/                 The page
scripts/                 Site build and live checks
.github/workflows/       The pipeline
```

## Run it locally

You need Python 3.14 and Google Chrome (for the PDF).

```bash
pip install -r requirements-dev.txt
python -m pytest backend
python scripts/build_site.py omaralqinneh.me
python -m http.server --directory dist
```

On a Mac, set `CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"` before the build. The visit counter stays hidden locally because there's no API.

## Move it to a new AWS account or domain

1. In the new account, open CloudFormation in the Region you want and create a stack from `bootstrap/account.yaml`. Fill in the domain and your GitHub details. The IDs come from `gh api users/OWNER --jq .id` and `gh api repos/OWNER/REPO --jq .id`.
2. Copy the four name servers from the stack's outputs to the domain registrar, and wait until `dig NS yourdomain` shows them.
3. Change the domain, Region, email and starting count in `infrastructure/site.auto.tfvars`.
4. Change the account ID and Region at the top of `.github/workflows/pipeline.yml`.
5. Push to `main`, then click the link in the AWS email to turn on alerts.

If the account already has a GitHub OIDC provider, a state bucket or a zone for the domain, remove those parts from the template first.

## Cost

The hosted zone is $0.50 a month. At this traffic, everything else should stay within AWS's free monthly allowances or cost a few cents.

## Author

Omar Al-Qinneh, [LinkedIn](https://www.linkedin.com/in/omar-alqinneh/)
