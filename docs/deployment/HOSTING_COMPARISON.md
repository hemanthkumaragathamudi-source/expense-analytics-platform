# Hosting Comparison for E TRACKER (India Context)

This comparison evaluates realistic backend and PostgreSQL 16 hosting choices for an early-stage personal finance / expense analytics Android app launched from **India** (nearest major cloud regions: **Mumbai** `ap-south-1` / `asia-south1`, and **Singapore** `ap-southeast-1` / `sin`).

*Pricing and free-tier terms reflect published provider tiers checked at preparation time (USD rates fluctuate; Indian cloud accounts typically incur **18% GST**).*

## 1. Managed PaaS & Serverless PostgreSQL (Staging & Low-Cost Launch)

| Provider | Role | Nearest India Region | Free Tier / Credits | Key Limitations / Sleep / Expiry | Estimated Monthly Cost (Small Active App) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Render** | FastAPI container + PG | **Singapore** (No Mumbai) | Free web service + Free PG (1 GB) | **Free web sleeps after 15 min idle** (30–60s cold start); **Free PG expires/deletes 30 days after creation** unless upgraded | Starter Web ($7) + Basic PG (~$6–$7) ≈ **$13–$14/mo** |
| **Railway** | FastAPI + PG | **Singapore** (No Mumbai) | Free trial / **$5/mo** Hobby credit | **Single-node PG sleeps after 5–10 min inactivity** unless App Sleeping disabled; free trial credit limited | Hobby (**$5/mo** base + usage) ≈ **$5–$12/mo** |
| **Fly.io** | FastAPI container (+ PG) | **Singapore (`sin`)** (No Mumbai compute/PG) | **$5/mo** credit with card | Pay-as-you-go; Fly Postgres is customer-managed unless using managed add-ons | 1x 256–512MB VM + small PG ≈ **$4–$10/mo** |
| **Koyeb** | FastAPI container + PG | **Singapore** (No Mumbai) | Eco free Nano service + 1 GB PG | **Free Eco DB capped at ~50 active hours/month** and auto-sleeps after 5 min idle | Starter web (~$5) + paid PG ≈ **$10–$18/mo** |
| **Neon** | Serverless PostgreSQL | **AWS Singapore** (`aws-ap-southeast-1`) | **$0/mo** Free (1 GB storage, 100 CU-hr/mo) | **Scale-to-zero after 5 min idle** (short wake latency on first query); no Mumbai region | Launch/Scale pay-as-you-go ≈ **$0 (staging) / $5–$19/mo** |
| **Supabase** | Managed PostgreSQL 15/16 | **Mumbai (`ap-south-1`)** & Singapore | **$0/mo** Free (500 MB DB, 5 GB egress) | **Free projects pause after 7 days of inactivity** (manual resume needed) | **Pro starts at $25/mo** (no pause, 8 GB DB, daily backups) |

## 2. Hyperscaler Managed Stacks (Mumbai Region, Production-Grade)

| Stack | Mumbai Region | Latency (India) | Strengths | Estimated Monthly Cost (Single Small Service + Managed DB) |
| :--- | :--- | :--- | :--- | :--- |
| **GCP Cloud Run + Cloud SQL (PostgreSQL 16)** | `asia-south1` (Mumbai) | Very low (~15–40 ms within India) | Cloud Run has generous free tier & **scales to zero ($0 compute when idle)**; Cloud SQL has automated backups & PITR; native GCP Secret Manager | Cloud Run ~$0–$5/mo + Cloud SQL micro/small ~$45–$65/mo ≈ **$50–$85/mo + 18% GST** |
| **AWS App Runner + RDS PostgreSQL 16** | `ap-south-1` (Mumbai) | Very low (~15–40 ms within India) | Tight VPC isolation between App Runner and private RDS subnet; automated RDS backups/PITR | App Runner (keeps provisioned RAM ~$5+/mo) + RDS `db.t3.micro`/`t4g.micro` ~$35–$55/mo ≈ **$45–$90/mo + 18% GST** |

## 3. Recommended Phased Path for E TRACKER

1. **Free / Near-Zero Staging:**
   - Backend container on **Render (Singapore)** or **Fly.io (`sin`)** + external PostgreSQL on **Neon (Singapore)** or **Supabase (Mumbai)**.
   - Why avoid Render's free PG even for staging? Because it expires after **30 days**. Neon Free ($0, 1 GB, 100 CU-hr/mo, permanent) or Supabase Free (Mumbai, note 7-day inactivity pause) avoids 30-day data wipes during ongoing staging QA.
2. **Low-Budget Paid Early Production (~$13–$25/mo):**
   - Always-on Starter container (**Render Singapore** / **Railway Hobby** / **Fly.io `sin`**) + paid Neon / Render Starter PG (~100–150 ms RTT from India, acceptable for personal expense tracking, zero cold starts).
3. **India-Resident Production (Low Latency, Strict Data Residency, PITR):**
   - **GCP Cloud Run + Cloud SQL (`asia-south1`, Mumbai)** — best idle-cost efficiency via Cloud Run scale-to-zero paired with Mumbai data residency and managed Cloud SQL backups/PITR (~₹4,500–₹7,500/mo + GST).

> **Decision Ownership:** E TRACKER's container, database, and CI hooks remain provider-independent. Provider selection, account creation, and budget approval remain exclusively with the repository owner.
