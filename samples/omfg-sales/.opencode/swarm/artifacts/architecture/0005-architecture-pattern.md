---
title: ADR-0005 — Architecture Pattern
status: proposed
context: >
  We need to structure the OMFG Books application code. The application has
  moderate business logic complexity — inventory management with atomic stock
  decrements, order lifecycle with status transitions, payment processing via
  Stripe, and cart management for both guests and registered users.

  Previous architecture used Django's modular monolith with apps as bounded
  contexts. The new architecture uses ASP.NET Core with a REST API consumed
  by an Angular SPA.

  Key concerns addressed:
  - Guest cart must not use server-side sessions (stateless JWT architecture)
  - Bounded-context folder structure for code organization
  - Customer-level authorization (users access only their own data)
  - API versioning strategy for post-MVP
decision: >
  Modular Monolith with a Controller → Service → Repository layered pattern
  within ASP.NET Core, organized by bounded context (feature folders).

  Architecture Layers:
  ```
  ┌──────────────────────────────────────┐
  │         Angular SPA (Browser)         │  (Frontend)
  ├──────────────────────────────────────┤
  │       ASP.NET Core Controllers        │  (API / Presentation)
  ├──────────────────────────────────────┤
  │      Application Services / DTOs      │  (Use Cases / Orchestration)
  ├──────────────────────────────────────┤
  │          Domain Services              │  (Business Logic)
  ├──────────────────────────────────────┤
  │     Entity Framework Core / Repos     │  (Data Access)
  ├──────────────────────────────────────┤
  │       PostgreSQL (via Npgsql)         │  (Persistence)
  └──────────────────────────────────────┘
  ```

  Backend Structure — Bounded Context Feature Folders:
  Each bounded context is a folder under `src/OMFG.Api/BoundedContexts/`
  containing its own Controller, Service, Models, DTOs, and EF configuration.

  ```
  src/OMFG.Api/
  ├── Program.cs
  ├── Middleware/                          # Cross-cutting middleware
  │   ├── ExceptionMiddleware.cs
  │   ├── RequestLoggingMiddleware.cs
  │   └── SecurityHeadersMiddleware.cs
  ├── Auth/                                # JWT, policies (cross-cutting)
  │   ├── JwtTokenService.cs
  │   └── Policies.cs
  ├── Data/                                # Shared DbContext + Migrations
  │   ├── AppDbContext.cs
  │   └── Migrations/
  ├── BackgroundJobs/
  │   └── ReservationCleanupJob.cs
  ├── BoundedContexts/
  │   ├── Accounts/
  │   │   ├── AccountsController.cs
  │   │   ├── AccountsService.cs
  │   │   ├── Models/
  │   │   │   └── Customer.cs
  │   │   ├── Dtos/
  │   │   │   ├── LoginRequest.cs
  │   │   │   ├── LoginResponse.cs
  │   │   │   └── RegisterCustomerRequest.cs
  │   │   └── Data/
  │   │       └── AccountsConfiguration.cs
  │   ├── Catalog/
  │   │   ├── CatalogController.cs
  │   │   ├── CatalogService.cs
  │   │   ├── Models/
  │   │   │   ├── Book.cs
  │   │   │   └── Category.cs
  │   │   ├── Dtos/
  │   │   │   ├── BookDto.cs
  │   │   │   ├── CreateBookRequest.cs
  │   │   │   └── UpdateBookRequest.cs
  │   │   └── Data/
  │   │       └── CatalogConfiguration.cs
  │   ├── Inventory/
  │   │   ├── InventoryController.cs
  │   │   ├── InventoryService.cs
  │   │   ├── Models/
  │   │   │   └── InventoryItem.cs
  │   │   ├── Dtos/
  │   │   │   └── InventoryAdjustmentDto.cs
  │   │   └── Data/
  │   ├── Cart/
  │   │   ├── CartController.cs
  │   │   ├── CartService.cs
  │   │   ├── Models/
  │   │   │   ├── Cart.cs
  │   │   │   └── CartItem.cs
  │   │   ├── Dtos/
  │   │   │   └── CartDto.cs
  │   │   └── Data/
  │   ├── Checkout/
  │   │   ├── CheckoutController.cs
  │   │   ├── CheckoutService.cs
  │   │   ├── Models/
  │   │   │   ├── Order.cs
  │   │   │   ├── OrderItem.cs
  │   │   │   └── ProcessedStripeEvent.cs
  │   │   ├── Dtos/
  │   │   │   ├── CheckoutRequest.cs
  │   │   │   └── OrderDto.cs
  │   │   └── Data/
  │   │       └── CheckoutConfiguration.cs
  │   └── Orders/
  │       ├── OrdersController.cs
  │       ├── OrdersService.cs
  │       ├── Models/
  │       │   └── OrderStatusTransition.cs
  │       ├── Dtos/
  │       │   └── OrderStatusUpdateDto.cs
  │       └── Data/
  └── wwwroot/
      └── (Angular build output)
  ```

  Bounded Context Responsibilities:

  1. Accounts — User management (Identity, JWT, roles)
     - IdentityUser<Guid> for user storage
     - Role-based authorization (ROLE_ADMIN, ROLE_CUSTOMER)
     - AccountService for admin-enrolled account creation
     - Login, token refresh, password set flows
     - Depends on: nothing (auth is cross-cutting, but controller lives here)

  2. Catalog — Books, Categories, browsing/search
     - Book entity, Category entity
     - CatalogService for CRUD + search
     - Cover image URL validation (HTTPS-only, no private IPs)
     - Depends on: Auth (admin check via [Authorize] attribute)

  3. Inventory — Stock tracking, low-stock alerts
     - Two-phase reservation: reserved_quantity + stock_quantity
     - InventoryService for atomic reserve/decrement/release
     - Audit logging for all stock changes
     - Background job releases expired reservations
     - Depends on: Catalog (Book reference)

  4. Cart — Shopping cart
     - CartService for add/remove/update/merge
     - Guest cart stored in Angular localStorage (JSON)
     - Logged-in user cart stored in database (CartItems.UserId)
     - Guest cart sent to server at checkout only
     - Merge endpoint: when guest logs in, merge localStorage cart with DB cart
     - Depends on: Catalog (Book reference), Accounts (optional user link)

  5. Checkout — Order placement, Stripe integration
     - CheckoutService orchestrating order creation + payment + stock reservation
     - StripeService wrapping Stripe SDK calls
     - StripeWebhookHandler for async payment confirmation
     - Two-phase stock reservation (reserve on order, decrement on webhook)
     - Depends on: Catalog, Inventory, Cart, Accounts

  6. Orders — Order management, state machine, fulfillment
     - Order entity with status machine (enum + transition validation)
     - OrderService for status transitions, audit logging
     - Depends on: Accounts (admin authorization)

  Guest Cart Design:
  - **No server-side sessions** — guest cart is stored entirely in Angular
    localStorage as serialized JSON
  - CartService in Angular manages localStorage read/write
  - Guest cart items are sent to the server in the request body **only at checkout time**
  - Checkout endpoint accepts `cartItems: [{ bookId, quantity }]` for guest users
  - When a guest logs in, the client calls `POST /api/cart/merge` with local cart items
  - Server merges items (adds new, updates quantities, preserves existing)
  - After successful merge or checkout, client clears localStorage cart
  - Benefits: truly stateless JWT architecture, no Redis/session cost,
    cart survives page refreshes within the same browser

  Customer-Level Authorization:
  - All customer-facing resource endpoints filter by JWT `sub` claim (user ID)
  - A customer can only access their own:
    - Cart (`WHERE UserId = @currentUserId`)
    - Orders (`WHERE CustomerId = @currentUserId`)
    - Profile data
  - Admin endpoints check `[Authorize(Roles = "ROLE_ADMIN")]` and bypass
    the user-ID filter
  - Implementation pattern:
    ```csharp
    // In controller
    [HttpGet("me/orders")]
    public async Task<IActionResult> GetMyOrders()
    {
        var userId = User.FindFirstValue(ClaimTypes.NameIdentifier);
        var orders = await _orderService.GetOrdersByCustomerAsync(Guid.Parse(userId));
        return Ok(orders);
    }
    ```
  - This ensures horizontal privilege escalation is impossible — even if
    a JWT is compromised, the attacker can only access data for that user ID
  - Admin controllers use separate endpoints with role authorization

  Transaction Boundaries:
  - CheckoutService MUST wrap order creation + stock reservation in a single
    database transaction using IDbContextTransaction or TransactionScope
  - Stripe Checkout Session creation MUST only happen after the transaction
    commits successfully
  - The EF Core DbContext instance is scoped per HTTP request (default)
  - Integration tests MUST verify that a database failure mid-checkout does NOT
    result in orphaned orders or phantom stock

  Cross-Cutting Concerns:
  - Authentication/Authorization: ASP.NET Core Identity + JWT middleware
  - Logging: Serilog with structured JSON, request logging middleware
  - Validation: FluentValidation integrated via filters
  - Error Handling: Global exception middleware returning ProblemDetails
  - API Documentation: Swagger/Swashbuckle with XML comments
  - Health Checks: ASP.NET Core Health Checks middleware with DB check
  - Rate Limiting: ASP.NET Core Rate Limiting middleware (see ADR-0007)
  - Security Headers: Custom middleware (see ADR-0007)

  API Versioning:
  - **MVP**: No versioning — /api/* routes only
  - **Post-MVP**: URL-prefix versioning via ASP.NET API Versioning library
    (`Microsoft.AspNetCore.Mvc.Versioning`)
  - Pattern: `/api/v2/orders`, `/api/v2/catalog`
  - Versioning added only when a breaking change is necessary
  - Existing endpoints remain available under old version for migration period

  What We Are NOT Doing:
  - No Clean/Hexagonal Architecture — the indirection of ports and adapters
    is unnecessary when we have only one API consumer (Angular) and one
    database (PostgreSQL).
  - No CQRS/Event Sourcing — no read/write separation needed at this scale.
  - No Microservices — a small team cannot justify multi-service ops for
    1-2 orders/day.
  - No MediatR or message bus — direct service invocation is simpler and
    keeps the call stack debuggable.
  - No DDD tactical patterns as formal constructs — service layer with
    proper validation is sufficient for this domain complexity.
  - No server-side sessions — guest cart uses localStorage.
rationale: >
  Modular Monolith: Gives us clean separation of concerns without
  distributed system complexity. Bounded-context feature folders within a
  single .NET project enforce separation while keeping deployment simple.

  Bounded-Context Folders over Flat Structure: Grouping controller, service,
  models, DTOs, and EF configuration within each bounded-context folder
  makes each feature self-contained. This directly addresses the engineering
  review finding that ADR-0005 claimed bounded contexts but ADR-0009/project-
  structure.yaml showed flat folders. The new structure is consistent.

  Guest Cart in localStorage: Eliminates the need for server-side sessions
  completely. The JWT architecture remains truly stateless. No Redis or
  in-memory session state required, saving ~$15/month. Guest cart data is
  only exposed to the server at checkout time, reducing attack surface.

  Customer-Level Authorization: Every customer-facing endpoint MUST filter
  by the authenticated user's ID from the JWT. This prevents horizontal
  privilege escalation — a compromised token for user A cannot access user B's
  data. Admin endpoints use role-based authorization to bypass the filter.
  This is defense-in-depth beyond just valid JWT verification.

  Transaction Boundaries: Explicitly documented to prevent the high-severity
  issue identified in security review — partial checkout failures causing
  inventory drift or overselling. Every service participating in a checkout
  operation must share the same DbContext and transaction.

  API Versioning: Post-MVP only. Adding versioning before it's needed adds
  unnecessary URL complexity. When needed, URL-prefix versioning is simpler
  than header-based versioning and more visible in logs and monitoring.
consequences:
  - positive: Simple mental model — one solution, one project, one database
  - positive: Standard ASP.NET Core patterns — any .NET developer can onboard quickly
  - positive: Bounded-context folders provide natural boundaries for future extraction
  - positive: Guest cart in localStorage keeps server stateless, saves Redis cost
  - positive: Customer-level authorization prevents horizontal privilege escalation
  - positive: Explicit transaction boundaries prevent data corruption in critical paths
  - positive: Swagger/Swashbuckle provides API docs automatically
  - negative: No hard module boundaries — feature folders can reference each other
    freely. Requires discipline in code review.
  - negative: Single project means all code compiles together — a breaking
    change in one feature blocks the whole build
  - negative: Guest cart merge logic needed on login (additional endpoint/feature)
  - negative: If the system grows significantly, the monolith may need splitting
  - negative: Angular must handle guest cart serialization/deserialization from localStorage
