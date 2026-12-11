# Architecture & Data Model

## 1. Deployment modes

The application has one tenant-aware codebase and schema.

- **Single-company:** one company record is provisioned for the installation. Workspace users are members of that company.
- **Multi-company SaaS:** companies are provisioned independently. A person may be a member of several companies and switches the active company in the workspace.
- **No shared business records:** customers, products, documents, stock and financial records always belong to one company.

A future self-hosted package can use the same schema and application configuration. It must not fork business logic.

## 2. Logical architecture

```text
React client
  ├── Workspace shell and module routes
  ├── Company context and permission-aware UI
  └── Typed data-access layer
          |
          v
Supabase Auth + PostgreSQL
  ├── Identity and company memberships
  ├── Company-scoped operational tables
  ├── Transactional posting functions
  ├── Row-level security policies
  └── Audit events
```

The browser is untrusted. The database is the final authority for tenant isolation, authorization and posting invariants. Privileged keys must never be shipped to the browser.

## 3. Identity and tenancy

### Core tables

- `profiles`: application profile keyed to `auth.users.id`.
- `companies`: tenant identity, legal name, base currency, timezone, country and configuration.
- `company_memberships`: user-to-company membership, status and assigned company role.
- `roles`: company-scoped role definitions.
- `permissions`: stable permission codes such as `sales.orders.create`.
- `role_permissions`: permissions granted to a role.
- `audit_events`: actor, company, action, entity type/id, timestamp and safe metadata.

The active company is a UI selection only. Every query and mutation must independently prove membership in the target company. Never trust a client-provided company ID by itself.

## 4. Business data domains

### CRM & Sales
- `contacts`: customers and suppliers; a contact can have both roles.
- `addresses`: billing and shipping addresses.
- `quotes` and `quote_lines`
- `sales_orders` and `sales_order_lines`
- `invoices` and `invoice_lines`
- `payments` and `payment_allocations`

### Purchasing
- `purchase_orders` and `purchase_order_lines`
- `goods_receipts` and `goods_receipt_lines`
- `supplier_bills`

### Inventory
- `products`: SKU, name, item type, unit of measure and tracking configuration.
- `warehouses` and `warehouse_locations`
- `stock_movements`: append-only quantity movements linked to source documents.
- `stock_balances`: rebuildable summary/cache, never the source of truth.

### Finance
- `accounts`: company chart of accounts.
- `journal_entries` and `journal_lines`
- `fiscal_periods`
- `tax_codes`
- `payment_allocations`

All tenant-owned tables include `company_id`, created/updated timestamps and appropriate foreign keys. Use UUID primary keys. Use `numeric(20, 4)` or a more precise domain-specific decimal type for quantities and money; currency precision is configured per currency.

## 5. Document lifecycle

Documents use explicit state machines. A draft can be edited; submitted documents can be approved, rejected or cancelled according to policy; posted documents cannot be silently rewritten.

### Sales
`draft quote → sent quote → accepted quote → sales order → fulfilment → invoice → payment allocation`

### Purchasing
`draft purchase order → approved purchase order → goods receipt → supplier bill → payment allocation`

Posting a document must be transactional: validate permissions and state, create its ledger effects, update its status, and write its audit event in one database transaction.

## 6. Ledger invariants

### Inventory
- A posted receipt adds quantity to a warehouse.
- A posted fulfilment removes quantity from a warehouse.
- A transfer creates linked outbound and inbound movements.
- Corrections create reversal/adjustment movements; they do not edit old movements.
- Negative stock is blocked by default, with a future company-level policy override.

### Finance
- Every posted journal entry has equal total debits and credits.
- Posted journal lines are immutable.
- Corrections use reversing entries.
- Invoices and bills create receivable/payable balances through controlled posting logic.
- Payment allocations cannot exceed the unapplied payment amount or document balance.

## 7. Security model

- Enable RLS on every table exposed through the Supabase Data API.
- Policies scope reads and writes through an active company membership.
- Updates require both a matching `USING` predicate and a `WITH CHECK` predicate.
- Do not use user-editable auth metadata for authorization.
- Roles and permissions live in trusted database records.
- Avoid broad SECURITY DEFINER functions. If privileged functions are unavoidable, tightly constrain inputs and privileges and test them independently.
- Audit access-sensitive and financial actions without storing secrets or unnecessary personal data.

## 8. API and frontend boundaries

The UI uses domain services rather than writing directly to arbitrary tables from components. Domain services expose operations such as:

- `createCustomer`
- `createQuote`
- `convertQuoteToOrder`
- `postGoodsReceipt`
- `postSalesInvoice`
- `recordPayment`

Posting operations must be server/database transactions. The client may create drafts but cannot manufacture ledger rows or set a document to a posted state directly.

## 9. Testing strategy

- Tenant isolation tests: user A cannot read or mutate company B data.
- Membership tests: removing membership removes access on the next authorized request.
- State-transition tests: invalid transitions are rejected.
- Inventory tests: receipts, fulfilments, transfers and reversals preserve the stock ledger.
- Finance tests: unbalanced entries cannot post; reversals preserve history.
- Workflow integration tests: a full sale and purchase update the correct ledgers exactly once.
- UI tests: navigation, empty states, loading states and permission-aware actions.

## 10. Phased delivery

1. App shell and tenant-aware identity.
2. Company setup, memberships and permissions.
3. Contacts and product catalogue.
4. Sales documents and customer balances.
5. Warehouse and stock movement ledger.
6. Purchasing and goods receipt.
7. Finance posting and payment allocation.
8. Reporting, audit review and hardening.

The current frontend is a demo shell. No production database, authentication, posting logic or tenant security is active yet.
