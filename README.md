# CRYPTEX

**Digital Asset KYC, AML & Blockchain Transaction Monitoring System**  
*AIE313 — Database System Mini Project*

[![Live Application](https://img.shields.io/badge/Live%20Application-Open-6D5CE7?style=for-the-badge)](https://cryptex-iota.vercel.app/) [![Source Code](https://img.shields.io/badge/Source%20Code-GitHub-181717?style=for-the-badge&logo=github)](https://github.com/Punnatron/CRYPTEX)

CRYPTEX is an educational web application prototype for a centralized digital asset exchange (CEX). It brings together customer identity verification (KYC), account and asset records, transaction records, anti-money laundering (AML) alerts, blockchain-related risk information, and an AI assistant in one role-based system.

> **Project scope:** CRYPTEX is a university database project that uses synthetic/demo data. It is not a live cryptocurrency exchange. It does not execute real trades, deposits, withdrawals, or blockchain transfers, and it does not perform live on-chain monitoring.

---

## Project Objectives

- Design a relational database that connects customer, KYC, account, transaction, AML, and blockchain-risk information.
- Build a role-based web application for managing customer information and KYC workflows.
- Present database information through PostgreSQL Views.
- Use SQL queries and analytical functions to summarize and examine project data.
- Provide an AI assistant that helps users ask questions about the system and retrieve permitted database information through predefined tools.

## Main Features

### 1. Authentication and Role-Based Access

The application uses Supabase Authentication and application roles to control access to pages and data.

| Role | Main responsibilities |
|---|---|
| `ADMIN` | Manage customer profiles and access the administration dashboard and permitted management modules. |
| `KYC_OFFICER` | Review customer identity information and KYC documents; approve, reject, or request additional information. |
| `AML_ANALYST` | Review AML alerts, investigation information, and blockchain-related risk data. |
| `CUSTOMER` | Register, manage their own KYC submission, and view permitted personal account and transaction information. |

Database access is also governed by Supabase Row Level Security (RLS) policies where configured. Hiding a page or menu in the frontend is not the only access-control mechanism.

### 2. Customer KYC and Identity Verification

- Capture customer profile information.
- Allow customers to submit KYC information and supporting documents.
- Provide a review workflow for KYC officers.
- Support approval, rejection, and requests for additional information.
- Display KYC status and related customer-risk information.

### 3. Customer Management

- Allow an authorized active administrator to create, view, update, and delete customer profiles when the database rules permit the action.
- Use Supabase RPC Functions for administrative customer-profile operations.
- Record administrative actions in the audit-log table.
- Prevent deletion when related KYC, risk, AML, or exchange records exist, according to the database function rules.

### 4. Accounts, Assets, and Transactions

- Organize customer accounts and supported digital-asset reference data.
- Store available and locked asset-balance records.
- Display transaction history and daily transaction summaries.
- Store example trading-order and execution records for database-design and analysis purposes.

All account, balance, transaction, order, and execution records in this project are synthetic/demo records. The application displays these records; it does not operate an actual exchange or execute transactions.

### 5. AML and Blockchain Risk Monitoring

- Store AML alerts and their risk indicators.
- Organize investigation cases and their related alerts and transactions.
- Store blockchain-network and address reference data.
- Store blockchain-address risk scores and display permitted risk summaries.

The monitoring data is prepared demo data. The project does not connect to a live blockchain analytics provider or monitor live blockchain activity.

### 6. Dashboard and Database Views

The staff dashboard uses PostgreSQL Views as data sources and presents the returned information as KPI cards, charts, and recent-record tables. The application uses the following Views:

| View | Purpose |
|---|---|
| `v_customer_kyc_status` | Customer KYC status information. |
| `v_customer_risk_summary` | Customer risk-assessment summary. |
| `v_account_asset_balance_summary` | Account and asset-balance summary. |
| `v_transaction_history` | Transaction-history information. |
| `v_daily_transaction_summary` | Daily transaction summary. |
| `v_blockchain_address_risk` | Blockchain-address risk information. |
| `v_aml_investigation_dashboard` | AML alert and investigation information. |

The frontend may further count, filter, sort, or group the rows returned by a View before displaying them.

### 7. AI Chatbot

CRYPTEX includes a Groq-powered assistant connected through a Supabase Edge Function. The project uses role-aware instructions and predefined query tools for supported data questions. These tools read from approved database Views within the user's permitted access scope; the assistant is not intended to generate arbitrary SQL statements from user prompts.

The project also includes a `chat_logs` table for storing user and assistant conversation records as part of the chat-history feature.

---

## Database Design

The PostgreSQL database is organized into four functional areas:

| Database area | Tables | Purpose |
|---|---:|---|
| Shared System | 4 | Shared user, administrator, audit-log, and chat-log information. |
| Customer KYC | 5 | Customer profiles, KYC officers, verifications, documents, and customer-risk assessments. |
| Account & Transaction | 10 | Accounts, assets, balances, transactions, networks, addresses, orders, and executions. |
| AML & Blockchain | 7 | AML analysts, risk indicators, alerts, investigation cases, case relationships, and address-risk scores. |
| **Total** | **26** | **Core relational database tables.** |

The project database also includes **7 Views** and **40 foreign-key constraints** in the submitted schema package to represent and enforce relationships between records.

### SQL Analysis

The course submission package contains `analysis_queries.sql` with 16 analytical queries (`Q1`–`Q16`). The queries demonstrate SQL techniques such as:

- `SELECT` and `JOIN`
- Aggregate functions such as `COUNT`, `SUM`, and `AVG`
- Grouping and ordering results
- Statistical and mathematical functions

### Dataset

The accompanying dataset archive contains synthetic CSV data for 25 tables, together with a row-count manifest and dataset documentation. `chat_logs` is populated through chatbot usage rather than being part of the initial synthetic CSV dataset.

> The database SQL script, `analysis_queries.sql`, and dataset ZIP are provided in the separate AIE313 course-submission package; they are not currently listed as files at the root of this GitHub repository.

---

## Technology Stack

| Area | Technologies |
|---|---|
| Frontend | React, Vite, JavaScript |
| Routing and UI | React Router, Lucide React |
| Charts | Recharts |
| Backend and Database | Supabase, PostgreSQL, Supabase JavaScript Client |
| Authentication and Storage | Supabase Auth, Supabase Storage |
| Server-side Functions | Supabase Edge Functions (Deno) |
| AI Service | Groq API (`openai/gpt-oss-20b`) |
| Deployment | Vercel |

---

## Application Architecture

```mermaid
flowchart TD
    U[User] --> R[React + Vite Web Application]
    R --> A[Supabase Authentication]
    R --> DB[Supabase PostgreSQL]
    R --> ST[Supabase Storage]
    DB --> T[26 Relational Tables]
    DB --> V[7 Database Views]
    R --> EF[Supabase Edge Function]
    EF --> G[Groq API]
    EF --> V
    V --> R
```

- React provides the user interface and calls Supabase through the Supabase JavaScript client.
- PostgreSQL stores relational records and provides Views for reporting and data retrieval.
- Supabase Auth identifies users; application roles and database policies control permitted access.
- The Edge Function handles the chatbot request and connects to the Groq service. Supported database-query tools use predefined Views and access rules.

---

## Getting Started

### Prerequisites

- Node.js and npm
- A Supabase project
- A Groq API key for the chatbot service
- Git

### 1. Clone the repository

```bash
git clone https://github.com/Punnatron/CRYPTEX.git
cd CRYPTEX
```

### 2. Install dependencies

```bash
npm install
```

### 3. Configure frontend environment variables

Copy the example environment file to `.env.local`.

**Windows PowerShell:**

```powershell
Copy-Item .env.example .env.local
```

**macOS / Linux:**

```bash
cp .env.example .env.local
```

Set the following values in `.env.local`:

```env
VITE_SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co
VITE_SUPABASE_PUBLISHABLE_KEY=YOUR_SUPABASE_PUBLISHABLE_KEY
```

Use the URL and publishable key from your own Supabase project. Do not put a Supabase service-role key or a Groq API key in frontend environment variables.

### 4. Configure the Supabase database and services

1. Create or select a **new/empty** Supabase project for a fresh installation.
2. Use the `database_script.sql` from the AIE313 submission package to create the schema, constraints, Views, functions/policies, and included synthetic records.
3. Follow the instructions in the dataset archive if you need to load the CSV files separately.
4. Configure `GROQ_API_KEY` as a Supabase Edge Function secret. Keep this key on the server side; never commit it to GitHub.
5. Deploy the `cryptex-chat` Edge Function if it is not already deployed in your Supabase project. For example, with the Supabase CLI:

   ```bash
   npx supabase login
   npx supabase link --project-ref YOUR_PROJECT_REF
   npx supabase secrets set GROQ_API_KEY=YOUR_GROQ_API_KEY
   npx supabase functions deploy cryptex-chat
   ```

**Important:** The database installation script is intended for a new or empty project. Do not run the full installation script again against an existing CRYPTEX database, because it may conflict with existing tables, functions, policies, or records.

### 5. Run the application locally

```bash
npm run dev
```

Vite will print the local development URL in the terminal.

### 6. Build and preview

```bash
npm run build
npm run preview
```

Run the linter with:

```bash
npm run lint
```

---

## Environment Variable and Secret Management

- `.env.example` contains placeholders only and documents the frontend Supabase settings.
- Create `.env.local` for local development; it is excluded from Git by `.gitignore`.
- Configure `GROQ_API_KEY` using Supabase Edge Function secrets, not in browser-exposed `VITE_` variables.
- Never commit passwords, private keys, service-role keys, access tokens, or API secrets.
- If a secret has ever been committed, removing it from the latest file is not sufficient; rotate the exposed secret and clean the Git history as appropriate.

---

## Project Limitations

- This is an academic prototype, not a production exchange or financial service.
- The supplied records are synthetic and intended for database development, demonstration, and SQL analysis.
- No real cryptocurrency is held, traded, deposited, withdrawn, or transferred by the application.
- Blockchain and AML information is based on stored demonstration records, not live blockchain surveillance.
- The database schema supports parent/main and sub-account relationships, but the current web application does not provide a full sub-account creation and management workflow.

---

## Team Responsibilities

The project was completed by two members with the following module responsibilities:

| Member | Main contribution |
|---|---|
| Member 1 | Customer KYC and Identity Verification: customer-profile design, KYC data relationships, document-submission and review workflow, and KYC-related Views. |
| Member 2 | Account and Transaction, AML and Blockchain Monitoring: account/asset and transaction data design, risk and investigation structures, related Views, SQL analysis, and chatbot integration. |

---

## Project Links

- **Live Web Application:** https://cryptex-iota.vercel.app/
- **GitHub Repository:** https://github.com/Punnatron/CRYPTEX

---

## Academic Disclaimer

CRYPTEX was developed as part of the **AIE313 Database System** course. It is intended for educational demonstration of relational database design, SQL, web application integration, role-based access, and database-driven reporting. It must not be used to make real financial, compliance, or investment decisions.

---

## CRYPTEX 2.0 — In Development

The next development phase is being built on the `feature/travel-rule-foundation` branch. It extends the original academic prototype with a staff-facing Travel Rule review workflow while keeping the existing demo application and database design intact.

**Current development scope**

- Additive PostgreSQL migrations for Travel Rule cases, policy profiles, wallet custody classification, wallet verification attempts, encrypted message envelopes and workflow events.
- Separate policy profiles for Thai CEX/VASP requirements and the ICO Portal consultation draft. The draft THB 30,000 reference threshold is scoped to `ICO_PORTAL` only and is not enforced for CEX transactions.
- Database-enforced workflow transitions, reviewer attribution and automatic append-only event history.
- Staff-only React review queue for creating a draft case from an existing synthetic deposit/withdrawal and recording manual assessment outcomes.
- GitHub Actions CI for Oxlint, Vite production builds, PostgreSQL migrations, RLS isolation and workflow-transition tests.

**Development status and limitations**

- The Travel Rule work is on a feature branch and is not part of the deployed live application.
- CI uses an isolated PostgreSQL fixture and synthetic test identities. The migrations have not been applied to the existing demonstration Supabase project.
- Wallet ownership and screening values in this phase are controlled prototype/manual test inputs. No cryptographic wallet signature verification, live sanctions/KYT screening, Travel Rule network transport or real blockchain transfer is connected.
- The prototype must not be used to make financial, legal or regulatory decisions.

See [Travel Rule Design](docs/CRYPTEX_2_0_TRAVEL_RULE_DESIGN.md), [Test Plan](docs/TRAVEL_RULE_TEST_PLAN.md), and [Development Changelog](docs/CRYPTEX_2_0_CHANGELOG.md).

[![CRYPTEX CI](https://github.com/Punnatron/CRYPTEX/actions/workflows/ci.yml/badge.svg?branch=feature%2Ftravel-rule-foundation)](https://github.com/Punnatron/CRYPTEX/actions/workflows/ci.yml)
