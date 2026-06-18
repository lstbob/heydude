---
title: ADR-0010 — Agent Selection for Implementation
status: proposed
context: >
  The swarm coordinator needs to know which implementation agents to
  activate during Phase 3 (Feature Implementation). Agent selection
  depends on the architecture decisions made in ADRs 0001-0009.

  Key architecture decisions affecting agent selection:
  - Architecture pattern: Modular monolith with bounded-context feature folders
  - Tech stack: ASP.NET Core Web API (.NET 8+) + Angular SPA
  - Frontend: Angular standalone components (separate SPA from backend)
  - Deployment: Docker + Railway with non-root user (no Kubernetes)
  - Database: PostgreSQL via Entity Framework Core with TLS enforcement
  - Testing: xUnit + Moq + Playwright (consolidated E2E at tests/OMFG.E2E.Tests/)
  - Authentication: ASP.NET Core Identity + JWT + HttpOnly cookie refresh tokens
  - Payment: Stripe Checkout with two-phase stock reservation
decision: >
  Agents to Activate:

  | Agent | Status | Rationale |
  |-------|--------|-----------|
  | swarm-spec | ✅ Active | Create OpenAPI specs (from .NET controllers) and test specifications per feature. Also create Angular service specs matching the API contract. |
  | swarm-application | ✅ Active | Implement service layer (business logic), DTOs, use cases in .NET services. This is the core business logic layer. |
  | swarm-web-api | ✅ Active | Implement ASP.NET Core controllers, middleware, auth configuration, EF Core DbContext, and API configuration. Must implement bounded-context folder structure. |
  | swarm-infrastructure | ✅ Active | EF Core migrations, Dockerfile (with non-root USER), docker-compose, Railway config, GitHub Actions CI/CD (including npm audit), Serilog logging, health checks, email integration with Polly retries. |
  | swarm-secops | ✅ Active | Security review per protocol — verify JWT configuration, CSP/HSTS headers, rate limiting (3-tier), password policies (10+ chars, 4 classes), progressive lockout, Stripe webhook signature verification + header null guard, secrets management, image URL validation, customer-level authorization. |
  | swarm-chief | ✅ Active | Final code review, quality gate before merging each feature. Verify all HIGH and MEDIUM findings from ADR-0011 are addressed. Verify bounded-context folder structure compliance. |

  Agents NOT Activated:

  | Agent | Status | Rationale |
  |-------|--------|-----------|
  | swarm-domain | ❌ Inactive | This project uses a service layer pattern, NOT tactical DDD (Aggregates, Domain Events, Value Objects). Business logic lives in .NET Services classes within bounded-context folders. The complexity level (bookstore with ~100 users/month) does not warrant the overhead of formal DDD patterns. The service layer provides sufficient separation of concerns. |
  | swarm-cloud | ❌ Inactive | Cloud infrastructure is minimal — a single Docker container deployed to Railway with managed PostgreSQL. No Kubernetes, no Terraform, no multi-region, no load balancers, no CDN. The swarm-infrastructure agent can handle Dockerfile (with non-root user), docker-compose.yml, and railway.toml. Adding a dedicated cloud agent would be over-engineering for a $5-15/month Railway deployment. |

  Feature Implementation Order (vertical slices):

  Following the priority order from user stories, each feature is
  implemented as a vertical slice through the full stack:

  1. Feature 1: Product Catalog (spec → application → web-api → infrastructure)
     - Backend: Book/Category models, EF Core config, CatalogController, CatalogService
     - Frontend: BookListComponent, BookDetailComponent, admin management
     - Security: Image URL validation (HTTPS + private IP rejection)

  2. Feature 2: Inventory Management (spec → application → web-api → infrastructure)
     - Backend: InventoryService with two-phase reservation (reserved_quantity)
     - Frontend: Admin low-stock dashboard, stock adjustment UI
     - Security: Atomic SQL operations, audit logging

  3. Feature 3: Browse & Search (spec → application → web-api → infrastructure)
     - Backend: Search endpoint with category filtering (indexed)
     - Frontend: SearchComponent, CategoryFilterComponent

  4. Feature 4: Shopping Cart (spec → application → web-api → infrastructure)
     - Backend: CartService, CartController (localStorage for guests, DB for users)
     - Frontend: CartListComponent, add-to-cart, localStorage persistence
     - Security: Customer-level authorization (filter by JWT sub claim)

  5. Feature 5: Customer Accounts (spec → application → web-api → infrastructure)
     - Backend: ASP.NET Core Identity setup, JWT, AuthController, refresh token cookies
     - Frontend: LoginComponent, ProfileComponent, AuthGuard, AuthInterceptor
     - Security: PBKDF2 (600K iterations), progressive lockout, HttpOnly cookies,
       security headers middleware, rate limiting

  6. Feature 6: Checkout & Payment (spec → application → web-api → infrastructure)
     - Backend: CheckoutService, StripeService, StripeWebhookHandler
     - Frontend: CheckoutFormComponent, PaymentMethodSelectorComponent, redirect to Stripe
     - Security: Two-phase reservation, webhook idempotency, header null guard,
       transaction safety

  7. Feature 7: Order Management (spec → application → web-api → infrastructure)
     - Backend: OrderService with state machine, OrdersController
     - Frontend: AdminOrderManagementComponent, OrderHistoryComponent
     - Security: Customer-level authorization, status transition validation,
       immutable audit log

  Each feature includes:
  - Backend tests (xUnit + Moq + WebApplicationFactory)
  - Frontend tests (Jasmine + Karma)
  - Security review (swarm-secops)
  - Code review (swarm-chief)
  - E2E tests (Playwright) for critical flows
rationale: >
  No DDD agent: The domain complexity is well-understood (bookstore).
  Tactical DDD patterns would add ceremony without benefit. .NET service
  classes are the right level of abstraction. The Controller → Service →
  EF Core pattern is standard for ASP.NET Core projects.

  No Cloud agent: The deployment target (Railway + Docker) is straightforward
  infrastructure work. Dockerfile, docker-compose.yml, and railway.toml
  are minimal. Non-root user configuration is handled by swarm-infrastructure.

  Security agent included: The architecture now addresses 23 findings from
  security and engineering reviews. Having a dedicated security review step
  ensures these mitigations are correctly implemented. Key areas to verify:
  - Two-phase stock reservation implementation
  - Webhook idempotency with unique constraint
  - Progressive lockout vs hard lockout
  - HttpOnly cookie refresh token storage
  - Security headers middleware (CSP, HSTS, etc.)
  - Image URL validation
  - Customer-level authorization filters

  Chief agent included: Automated code review catches bugs, style issues,
  and architectural drift before they compound. Particularly important for
  ensuring bounded-context folder discipline is maintained.

  Implementation order follows user story priority: product management first
  (admin needs to add books), then inventory, then customer-facing features
  (browse, cart, checkout), then management features. Each feature is a
  complete vertical slice that can be demoed independently.
consequences:
  - positive: Implementation team is lean — 6 agents focused on the work that matters
  - positive: No time wasted on DDD ceremony or cloud infrastructure not needed
  - positive: Each feature is a deployable vertical slice from database to UI
  - positive: Security is a first-class concern with dedicated review
  - positive: Each feature's security requirements are explicitly documented
  - positive: Bounded-context folder structure enforced during implementation
  - negative: swarm-domain patterns could help if the order state machine grows complex
  - negative: If we later need sophisticated infrastructure (CDN, staging, blue-green),
    we would revisit the cloud agent decision
  - negative: The Angular SPA adds frontend implementation work not present in
    the previous Django + HTMX architecture
  - negative: Security review of 23 items may slow initial feature velocity
