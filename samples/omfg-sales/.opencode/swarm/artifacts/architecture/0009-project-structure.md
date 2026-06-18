---
title: ADR-0009 — Project Structure
status: proposed
context: >
  We need a consistent, predictable directory layout for OMFG Books that
  supports:
  - ASP.NET Core Web API backend with modular monolith pattern
  - Angular SPA frontend with standalone components
  - Bounded-context feature folders (aligned with ADR-0005)
  - Clear separation of concerns (API, business logic, data access)
  - Easy navigation for the team
  - Docker-based deployment
  - Standard .NET and Angular conventions
  - Consolidated E2E test location
decision: >
  The project uses a monorepo structure with separate directories for the
  .NET backend and Angular frontend, sharing a root-level Docker configuration.
  The backend uses bounded-context feature folders (not flat Controllers/Services/Models).

  Top-Level Structure:
  ```
  omfg-books/
  ├── src/
  │   ├── OMFG.Api/                   # ASP.NET Core Web API project
  │   └── OMFG.Web/                   # Angular SPA project
  ├── tests/
  │   ├── OMFG.Api.Tests/             # .NET unit tests
  │   ├── OMFG.Api.IntegrationTests/  # .NET integration tests (WebApplicationFactory)
  │   └── OMFG.E2E.Tests/             # Playwright E2E tests (consolidated — NOT in src/OMFG.Web/)
  ├── docker-compose.yml              # Local dev: .NET + PostgreSQL + Angular
  ├── Dockerfile                       # Production multi-stage build (Angular + .NET)
  ├── .github/
  │   └── workflows/
  │       └── ci.yml                  # GitHub Actions CI pipeline
  └── README.md
  ```

  Backend Structure — Bounded-Context Feature Folders (src/OMFG.Api/):
  ```
  src/OMFG.Api/
  ├── Program.cs                       # Application entry point, service registration
  ├── appsettings.json                 # Shared configuration
  ├── appsettings.Development.json     # Dev overrides
  ├── appsettings.Production.json      # Production overrides
  ├── Middleware/                      # Cross-cutting middleware
  │   ├── ExceptionMiddleware.cs       # Global error handling → ProblemDetails
  │   ├── RequestLoggingMiddleware.cs  # Structured request logging
  │   └── SecurityHeadersMiddleware.cs # CSP, HSTS, X-Frame-Options, etc.
  ├── Auth/                            # Authentication & authorization (cross-cutting)
  │   ├── JwtTokenService.cs           # JWT generation & validation
  │   └── Policies.cs                  # Authorization policies
  ├── Data/                            # Shared DbContext & Migrations
  │   ├── AppDbContext.cs              # Main DbContext (registers all entity configs)
  │   └── Migrations/                  # EF Core migrations (auto-generated)
  ├── BackgroundJobs/                  # Background services
  │   └── ReservationCleanupJob.cs     # Releases expired stock reservations
  ├── BoundedContexts/                 # Feature modules by bounded context
  │   ├── Accounts/                    # User management, auth endpoints
  │   │   ├── AccountsController.cs    # Login, refresh, profile endpoints
  │   │   ├── AccountsService.cs       # Account creation, password management
  │   │   ├── Models/
  │   │   │   └── Customer.cs          # Extended IdentityUser<Guid>
  │   │   ├── Dtos/
  │   │   │   ├── LoginRequest.cs
  │   │   │   ├── LoginResponse.cs
  │   │   │   └── RegisterCustomerRequest.cs
  │   │   └── Data/
  │   │       └── AccountsConfiguration.cs  # EF Core config for Customer
  │   ├── Catalog/                     # Books, categories, browsing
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
  │   ├── Inventory/                   # Stock tracking, reservations
  │   │   ├── InventoryController.cs
  │   │   ├── InventoryService.cs      # Reserve, decrement, release, manual adjust
  │   │   ├── Models/
  │   │   │   └── InventoryItem.cs
  │   │   ├── Dtos/
  │   │   │   └── InventoryAdjustmentDto.cs
  │   │   └── Data/
  │   ├── Cart/                        # Shopping cart
  │   │   ├── CartController.cs
  │   │   ├── CartService.cs           # Add/remove/update/merge
  │   │   ├── Models/
  │   │   │   ├── Cart.cs
  │   │   │   └── CartItem.cs
  │   │   ├── Dtos/
  │   │   │   └── CartDto.cs
  │   │   └── Data/
  │   ├── Checkout/                    # Order placement, Stripe integration
  │   │   ├── CheckoutController.cs
  │   │   ├── CheckoutService.cs       # Orchestrates order+payment+stock
  │   │   ├── StripeService.cs         # Stripe SDK wrapper
  │   │   ├── StripeWebhookHandler.cs  # Webhook processing
  │   │   ├── Models/
  │   │   │   ├── Order.cs
  │   │   │   ├── OrderItem.cs
  │   │   │   └── ProcessedStripeEvent.cs
  │   │   ├── Dtos/
  │   │   │   ├── CheckoutRequest.cs
  │   │   │   └── OrderDto.cs
  │   │   └── Data/
  │   │       └── CheckoutConfiguration.cs
  │   └── Orders/                      # Order management, fulfillment
  │       ├── OrdersController.cs
  │       ├── OrdersService.cs         # Status transitions, audit logging
  │       ├── Models/
  │       │   └── OrderStatusTransition.cs
  │       ├── Dtos/
  │       │   └── OrderStatusUpdateDto.cs
  │       └── Data/
  ├── Extensions/                      # Extension methods
  │   ├── ServiceCollectionExtensions.cs
  │   └── HealthCheckExtensions.cs
  ├── Properties/
  │   └── launchSettings.json
  └── wwwroot/                         # Angular build output (served by .NET)
      └── (ng build output — gitignored, generated at build time)
  ```

  Frontend Structure (src/OMFG.Web/):
  ```
  src/OMFG.Web/
  ├── angular.json                      # Angular CLI configuration
  ├── package.json                      # NPM dependencies (pinned to exact versions)
  ├── tsconfig.json                     # TypeScript configuration
  ├── tailwind.config.js                # Tailwind CSS configuration
  ├── proxy.conf.json                   # Dev proxy to .NET API
  ├── src/
  │   ├── index.html                    # SPA entry point
  │   ├── main.ts                       # Angular bootstrap
  │   ├── app/
  │   │   ├── app.component.ts          # Root component
  │   │   ├── app.config.ts             # Standalone app configuration
  │   │   ├── app.routes.ts             # Root routing configuration
  │   │   ├── core/                     # Singleton services & guards
  │   │   │   ├── services/
  │   │   │   │   ├── auth.service.ts
  │   │   │   │   ├── cart.service.ts   # Manages localStorage guest cart
  │   │   │   │   ├── catalog.service.ts
  │   │   │   │   └── order.service.ts
  │   │   │   ├── guards/
  │   │   │   │   ├── auth.guard.ts
  │   │   │   │   └── admin.guard.ts
  │   │   │   ├── interceptors/
  │   │   │   │   ├── auth.interceptor.ts  # JWT attachment + cookie refresh
  │   │   │   │   └── error.interceptor.ts
  │   │   │   └── models/
  │   │   │       ├── book.model.ts
  │   │   │       ├── cart.model.ts
  │   │   │       ├── order.model.ts
  │   │   │       └── user.model.ts
  │   │   ├── features/                 # Lazy-loaded feature modules
  │   │   │   ├── catalog/              # Browse, search, book detail
  │   │   │   │   ├── catalog.routes.ts
  │   │   │   │   ├── book-list/
  │   │   │   │   ├── book-detail/
  │   │   │   │   └── search/
  │   │   │   ├── cart/                 # Shopping cart
  │   │   │   │   ├── cart.routes.ts
  │   │   │   │   └── cart-list/
  │   │   │   ├── checkout/             # Checkout flow
  │   │   │   │   ├── checkout.routes.ts
  │   │   │   │   ├── checkout-form/
  │   │   │   │   └── order-confirmation/
  │   │   │   ├── auth/                 # Login, profile, order history
  │   │   │   │   ├── auth.routes.ts
  │   │   │   │   ├── login/
  │   │   │   │   ├── profile/
  │   │   │   │   └── order-history/
  │   │   │   └── admin/                # Admin dashboard
  │   │   │       ├── admin.routes.ts
  │   │   │       ├── dashboard/
  │   │   │       ├── book-management/
  │   │   │       ├── order-management/
  │   │   │       └── customer-management/
  │   │   ├── shared/                   # Shared components & utilities
  │   │   │   ├── components/
  │   │   │   │   ├── header/
  │   │   │   │   ├── footer/
  │   │   │   │   ├── book-card/
  │   │   │   │   ├── pagination/
  │   │   │   │   └── loading-spinner/
  │   │   │   ├── directives/
  │   │   │   └── pipes/
  │   │   └── layouts/                  # Layout components
  │   │       ├── main-layout/
  │   │       └── admin-layout/
  │   ├── assets/
  │   │   └── images/
  │   └── styles/
  │       └── styles.css                # Global styles + Tailwind imports
  ```

  Test Project Structure:
  ```
  tests/
  ├── OMFG.Api.Tests/                   # xUnit unit tests
  │   ├── Services/
  │   │   ├── StockServiceTests.cs
  │   │   ├── OrderServiceTests.cs
  │   │   ├── CartServiceTests.cs
  │   │   └── StripeServiceTests.cs
  │   └── Auth/
  │       └── JwtTokenServiceTests.cs
  ├── OMFG.Api.IntegrationTests/         # xUnit + WebApplicationFactory + Testcontainers
  │   ├── Controllers/
  │   │   ├── CatalogControllerTests.cs
  │   │   ├── CheckoutControllerTests.cs
  │   │   └── AuthControllerTests.cs
  │   └── Webhooks/
  │       └── StripeWebhookTests.cs
  └── OMFG.E2E.Tests/                   # Playwright E2E tests (CONSOLIDATED)
      ├── playwright.config.ts
      ├── fixtures/
      │   └── auth-fixture.ts           # Admin + customer auth setup
      └── specs/
          ├── guest-checkout.spec.ts
          ├── registered-checkout.spec.ts
          └── admin-flow.spec.ts
  ```

  Note: E2E tests are consolidated to `tests/OMFG.E2E.Tests/`. There is
  NO `src/OMFG.Web/e2e/` directory. This follows the standard .NET convention
  of placing all test projects under a `tests/` directory at the solution root.

  Root-Level Files:
  ```
  ├── Dockerfile                         # Multi-stage: npm build → dotnet publish → runtime
  ├── docker-compose.yml                 # Local: .NET API + PostgreSQL + optional Angular dev server
  ├── .env.example                       # Environment variable template (placeholders only)
  ├── .gitignore
  ├── .github/workflows/ci.yml           # CI pipeline (tests + npm audit)
  └── README.md                          # Setup & dev instructions
  ```
rationale: >
  Bounded-Context Feature Folders: This structure resolves the contradiction
  identified in the engineering review. ADR-0005 committed to bounded-context
  feature folders, but ADR-0009 and project-structure.yaml showed flat
  Controllers/Services/Models/ folders. The revised structure aligns both
  documents. Each bounded context is self-contained with its own controller,
  service, models, DTOs, and EF configuration. This makes features easier
  to navigate and reason about.

  Cross-cutting code (Middleware, Auth, Data/AppDbContext, BackgroundJobs)
  lives at the project root level and is shared across bounded contexts.
  This prevents duplication while keeping feature code encapsulated.

  The Data/ folder at the root level contains AppDbContext (which discovers
  and applies all entity configurations from bounded contexts) and shared
  Migrations. Individual bounded contexts declare their own EF configuration
  classes that AppDbContext discovers via AddFromAssembly or explicit registration.

  Consolidated E2E Tests: Moving Playwright tests out of `src/OMFG.Web/e2e/`
  into `tests/OMFG.E2E.Tests/` follows the standard .NET convention. This
  ensures all test projects are at the same level, regardless of test type.
  It also prevents confusion about where E2E tests should be added.

  Monorepo with src/tests split: Standard .NET convention. The solution
  (.sln) references all projects. Shared configuration via Directory.Build.props.

  Feature Folders in Angular: Angular convention for organizing standalone
  components by feature. Each feature has its own routing, components,
  and tests within the feature folder.

  Docker multi-stage builds: The production Dockerfile first builds Angular
  (npm ci → ng build), then builds .NET (dotnet publish), and copies the
  Angular output into the .NET wwwroot directory. The final runtime image
  contains only the .NET runtime + compiled code + static files. The
  container runs as a non-root user for security.
consequences:
  - positive: Bounded-context folders align with ADR-0005 architecture pattern
  - positive: Feature-focused organization — all files for a bounded context in one place
  - positive: Clear separation between backend and frontend concerns
  - positive: Angular lazy loading keeps initial bundle size small
  - positive: Docker multi-stage produces minimal production images (~200 MB)
  - positive: Test projects mirror source structure for easy navigation
  - positive: Consolidated E2E tests in standard location
  - positive: No `src/OMFG.Web/e2e/` confusion — single E2E test project
  - negative: Monorepo means the entire codebase is in one repository
  - negative: Angular and .NET have different developer workflows (npm vs dotnet)
  - negative: Docker multi-stage builds are slower than single-stage
  - negative: Some cross-cutting code is duplicated in intent (AppDbContext must
    register configurations from each bounded context)
