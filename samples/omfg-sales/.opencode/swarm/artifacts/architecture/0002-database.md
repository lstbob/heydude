---
title: ADR-0002 — Database
status: proposed
context: >
  We need a database for OMFG Books that handles product catalog, inventory,
  orders, customer accounts, and cart data. Scale is very low (~100 users/month,
  1-2 orders/day). Key requirements:

  - Atomic stock decrement on order placement (SET stock = stock - ? WHERE stock >= ?)
  - Reliable concurrent access (no overselling)
  - Daily automated backups with 30-day retention
  - Simple to operate (small team, limited DevOps)
  - Low cost (part of ~$100/month infra budget)
  - Entity Framework Core ORM compatibility
  - TLS required for all database connections
  - Proper indexing for query performance
decision: >
  PostgreSQL hosted on a managed platform (same as the application).

  Configuration:
  - PostgreSQL 16+
  - UUID primary keys (mapped to .NET Guid)
  - Connection pooling via Npgsql connection string (MaxPoolSize=100)
  - Entity Framework Core with Npgsql provider for ORM
  - Daily automated backups via platform-managed snapshots or pg_dump
  - 1 GB storage minimum (sufficient for this use case)
  - **TLS enforced**: Connection string MUST include `sslmode=require`
    (e.g., `Host=...;Database=...;Username=...;Password=...;sslmode=require`)
  - **Startup validation**: Program.cs validates that the connection string
    includes sslmode=require in non-development environments

  Entity Framework Core Mapping:
  - DbContext with DbSet<Book>, DbSet<Order>, DbSet<CartItem>, etc.
  - EF Core migrations for schema versioning
  - Fluent API for precise mapping (table names, column types, indexes)
  - Owned entity types for value objects (Address, Money) if needed
  - Shadow properties for audit fields (CreatedAt, UpdatedAt)
  - Concurrency tokens for optimistic locking on stock updates

  Indexing Strategy:
  - **Books.CategoryId** — Index for category filter queries
  - **Books.Title** — Index for search-by-title queries (GIN trigram index
    for partial-match support via pg_trgm)
  - **Books.ISBN** — Unique index (already implied by business rule, explicit)
  - **Orders.CustomerId** — Index for customer order history queries
  - **Orders.Status** — Index for admin order filtering by status
  - **CartItems.UserId** — Index for retrieving logged-in user's cart
  - **ProcessedStripeEvents.EventId** — **Unique** index for webhook
    idempotency enforcement (prevents duplicate Stripe event processing)
  - EF Core migration scripts will explicitly define these indexes via
    the Fluent API or raw SQL in migrations

  Key Implementation Patterns:
  - Atomic stock decrement via raw SQL or EF Core's ExecuteSqlInterpolated:
    UPDATE "Books" SET stock_quantity = stock_quantity - @quantity
    WHERE id = @bookId AND stock_quantity >= @quantity
  - RETURNING clause to verify the update affected a row
  - Stripe event IDs stored with **unique constraint** for webhook idempotency
  - Transaction scope wrapping order creation + stock decrement
  - Two-phase reservation for Stripe orders (reserved_quantity column)

  Connection String Security:
  - Database credentials stored in Railway environment variables only
  - NEVER committed to source code or .env files
  - DOTNET_Environment validation ensures Production config uses sslmode=require
  - Railway's internal networking still requires TLS between app and database
rationale: >
  PostgreSQL is the best general-purpose relational database. Its MVCC
  implementation guarantees correct atomic stock decrements even under
  concurrent load — critical for preventing overselling.

  Entity Framework Core has excellent PostgreSQL support via the
  Npgsql provider. Features include full LINQ translation, automatic
  migrations, PostgreSQL-specific types, and connection pooling.

  Managed PostgreSQL services (Railway, DigitalOcean, Azure) provide
  automated backups, point-in-time recovery, and TLS enforcement at
  $5-15/month — well within budget.

  UUIDs (mapped to .NET Guid) are chosen over auto-increment integers
  to prevent enumeration attacks on order IDs and to simplify future
  migration away from the monolith without ID conflicts.

  **TLS (sslmode=require)**: Prevents network-level eavesdropping on
  database traffic. Even within Railway's internal network, TLS ensures
  data-in-transit protection. This addresses CWE-319 (Cleartext
  Transmission of Sensitive Information).

  **Indexes**: Without proper indexes, queries against Orders (by
  customer or status) and Catalog (by category or title) would require
  sequential scans. At this scale it wouldn't be catastrophic, but
  indexes are cheap and prevent performance degradation as data grows.
  The unique index on ProcessedStripeEvents.EventId is critical for
  webhook idempotency — it's the mechanism that prevents duplicate
  payment confirmation processing.

  **sslmode=require enforced at startup**: Prevents accidental
  misconfiguration where a developer deploys with TLS disabled,
  exposing production database traffic. The startup check fails fast
  with a clear error message.
consequences:
  - positive: Reliable atomic operations for inventory — no overselling risk
  - positive: EF Core migrations keep schema changes versioned and repeatable
  - positive: Npgsql provider is mature and well-maintained with active community
  - positive: Managed PostgreSQL handles backups, TLS, and maintenance
  - positive: UUIDs prevent ID enumeration and allow safe data merging
  - positive: TLS enforcement prevents network-level data exposure
  - positive: Proper indexes ensure query performance as data grows
  - positive: Unique index on EventId enforces webhook idempotency at DB level
  - negative: Slightly higher hosting cost than SQLite (~$5-7/month)
  - negative: Atomic stock decrement requires raw SQL (not pure LINQ)
  - negative: EF Core abstractions can produce inefficient queries if not monitored
  - negative: Database connection management adds operational considerations
  - negative: Additional indexes slightly slow write operations (acceptable trade-off)
