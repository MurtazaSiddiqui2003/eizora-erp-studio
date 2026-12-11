# Eizora ERP Studio

A modular, universal business management platform for single-company deployments and multi-company SaaS.

> **We run the business behind the business.**

## Product direction
- Audience: universal — businesses across industries.
- Deployment: standalone single-company and multi-company SaaS.
- Architecture: shared multi-tenant foundation; standalone is a one-company instance.
- Principle: real connected workflows over decorative dashboards.

## MVP
1. Company workspace, membership and permissions.
2. CRM & Sales: customers, quotations, orders and invoices.
3. Purchasing: suppliers, purchase orders and goods receiving.
4. Inventory: products, warehouses and stock ledger.
5. Finance foundation: accounts, journals, payments, receivables and payables.
6. Audit trail and reporting.

HR, projects, manufacturing, advanced analytics and integrations are later modules.

## Core workflows
- Quote → Sales order → Fulfilment → Invoice → Payment.
- Purchase order → Goods receipt → Stock movement → Supplier bill → Payment.
- Every stock and financial effect is traceable to its source document.

## Architecture
| Layer | Choice |
|---|---|
| Frontend | React + TypeScript + Vite |
| Styling | Tailwind CSS |
| Backend | Supabase PostgreSQL + Auth (integration phase) |
| Authorization | Company-scoped membership, roles, permissions and RLS |
| Hosting | Vercel |

## Business and security rules
- Every tenant-owned record has a company_id.
- Membership and roles are company-scoped.
- Authorization is enforced in database policies and trusted server code, not only in UI.
- Money uses decimal database types.
- Posted financial and stock transactions are immutable; correct them through reversals.
- Stock is derived from an append-only movement ledger.
- Journal entries must balance before posting.
- Important actions create audit events.

## Development status
This repository starts with the specification and frontend foundation. The initial interface is a demo shell, not connected to a production database and not suitable for live accounting or inventory operations.

## Local development
```bash
npm install
npm run dev
```
