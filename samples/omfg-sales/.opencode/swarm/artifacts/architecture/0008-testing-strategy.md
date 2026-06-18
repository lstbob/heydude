---
title: ADR-0008 — Testing Strategy
status: proposed
context: >
  OMFG Books is a business-facing application handling real payments and
  inventory. Test coverage is essential to prevent:
  - Overselling inventory (critical — atomic decrement must be verified)
  - Double charges or payment failures
  - Order status transition violations
  - Broken cart or checkout flows
  - Security regressions (JWT bypass, role escalation, rate limiting bypass)

  The team has expertise in both .NET testing (xUnit, Moq) and Angular
  testing (Jasmine/Karma).

  A clear test seeding strategy is needed to ensure consistent, isolated
  test data across unit, integration, and E2E tests.
decision: >
  xUnit + Moq for .NET backend tests, Jasmine + Karma for Angular unit
  tests, Playwright for end-to-end testing (single project location:
  tests/OMFG.E2E.Tests/).

  Test Pyramid:
  ```
         ┌───────────┐
         │    E2E     │  ← 2-3 critical paths (checkout flows)
         │   (few)    │
        ┌┴───────────┴┐
        │ Integration  │  ← Controller tests, webhook tests, DB interaction
        │  (some)      │
       ┌┴──────────────┴┐
       │   Unit tests    │  ← Service layer, domain logic, validators
       │   (many)        │
       └─────────────────┘
  ```

  Backend Testing (.NET):

  1. Unit Tests (Most) — xUnit + Moq
  - Scope: Service layer methods, domain logic, validation
  - Mock EF Core DbContext via InMemory provider or Moq
  - Key areas: StockService.AtomicDecrement, OrderService.TransitionStatus,
    StripeService.CreateCheckoutSession, CartService.AddItem
  - FluentAssertions for readable assertions
  - Bogus for realistic test data generation
  - Test naming: [Method]_[Scenario]_[ExpectedResult]
  - **InMemory provider is acceptable for non-critical unit tests only**
    (no constraint/transaction testing)

  2. Integration Tests (Some) — xUnit + WebApplicationFactory
  - Scope: Controller endpoints, Stripe webhook handler, EF Core queries
  - Pattern: ASP.NET Core's WebApplicationFactory<Program> for in-memory
    test server
  - **PostgreSQL via Testcontainers** (not SQLite) for realistic DB testing
  - Key areas: Checkout flow, stock atomicity, auth endpoints, webhook handling
    - Checkout integration tests MUST verify that a database failure mid-checkout
      does NOT result in orphaned orders or phantom stock
  - Stripe webhook tests: Mock Stripe SDK at the HttpClient level using
    WireMock.NET or similar
  - **All critical tests (stock atomicity, checkout, order state machine)
    use Testcontainers.PostgreSql, not InMemory provider**

  3. E2E Tests (Few) — Playwright (in tests/OMFG.E2E.Tests/)
  - Scope: Critical user journeys crossing frontend + backend
  - Pattern: Playwright running against a deployed instance or local dev server
  - Test data: Seeded via API calls or database seed scripts
  - **Critical paths**:
    1. Guest: Browse → Add to cart → Checkout (cash/pickup) → Confirmation
    2. Registered user: Login → Browse → Add to cart → Stripe → Confirmation
    3. Admin: Login → Create book → Manage order → Update status
  - These run in CI only (not during local development)
  - **E2E test location consolidated**: All Playwright tests live in
    `tests/OMFG.E2E.Tests/` (NOT in `src/OMFG.Web/e2e/`)

  Test Seeding Strategy:
  - **Integration tests**: Seed data directly via DbContext in test setup
    (`[TestInitialize]` or constructor). Each test class creates its own
    seed data using Bogus for realistic but deterministic data. The
    Testcontainers database is fresh for each test run.
    ```csharp
    // Integration test seed pattern
    public class CheckoutControllerTests : IClassFixture<PostgreSqlContainer>
    {
        private async Task SeedTestData(AppDbContext db)
        {
            db.Books.Add(new Book
            {
                Id = Guid.NewGuid(),
                Title = "Test Book",
                StockQuantity = 10,
                Price = 19.99m
            });
            await db.SaveChangesAsync();
        }
    }
    ```
  - **E2E tests**: Seed data via **API calls in Playwright `beforeAll()`**
    rather than direct database access. This tests through the full API
    layer and doesn't require database credentials in the test runner.
    ```typescript
    // Playwright seed pattern
    let createdBookId: string;
    test.beforeAll(async ({ request }) => {
      // Admin creates a book via API
      const response = await request.post('/api/catalog/books', {
        data: {
          title: 'E2E Test Book',
          author: 'Test Author',
          isbn: `978-${Date.now()}`, // Unique ISBN
          price: 14.99,
          stockQuantity: 5
        },
        headers: { Authorization: `Bearer ${adminToken}` }
      });
      createdBookId = (await response.json()).id;
    });
    ```
  - **Each test gets isolated data**: Tests use unique ISBNs, UUIDs, etc.
    to prevent test interdependency. `test.beforeEach()` or `[TestInitialize]`
    resets state where needed.
  - **No shared mutable state** between tests

  Frontend Testing (Angular):

  1. Unit Tests (Most) — Jasmine + Karma (or Jest)
  - Scope: Components, services, guards, interceptors, pipes
  - Angular TestBed for component testing
  - HttpClientTestingModule for HTTP mock
  - RouterTestingModule for route guard tests
  - Key areas: AuthService, AuthGuard, CartService, AdminGuard
  - StoreService with BehaviorSubject for state testing

  2. Component Tests — Jasmine + Karma
  - Scope: Template rendering, event handling, form validation
  - Angular CDK Testbed Harnesses for component interaction
  - Isolated tests (no HTTP, no routing) for pure component logic
  - Shallow component tests for template validation

  3. E2E Tests — Playwright (shared project with backend E2E)
  - Testing full user journeys with Angular app + .NET API
  - Same Playwright project as backend E2E tests (tests/OMFG.E2E.Tests/)

  CI Integration:
  - GitHub Actions: Run all tests on every push and PR
  - Backend: dotnet test with PostgreSQL Testcontainers
  - Frontend: ng test --browsers=ChromeHeadless --watch=false
  - E2E: Playwright tests in separate CI job (runs on main branch pushes)
  - Coverage target: 80% minimum (backend service layer, frontend services)
  - **npm audit runs in CI** — fails build on HIGH/CRITICAL vulnerabilities

  Configuration:
  ```xml
  <!-- .csproj test project references -->
  <PackageReference Include="Microsoft.NET.Test.Sdk" />
  <PackageReference Include="xunit" />
  <PackageReference Include="xunit.runner.visualstudio" />
  <PackageReference Include="Moq" />
  <PackageReference Include="FluentAssertions" />
  <PackageReference Include="Bogus" />
  <PackageReference Include="Testcontainers.PostgreSql" />
  <PackageReference Include="Microsoft.AspNetCore.Mvc.Testing" />
  ```

  What to Test vs. Not Test:
  - Test: All service layer methods, controller authorization, stock atomicity,
    order state machine, webhook handling, cart logic, form validation,
    Angular component rendering, auth guards
  - Don't test: ASP.NET Core framework internals, EF Core query translation,
    Angular framework internals, third-party library internals

  Test/Prod Database Parity:
  - Use Testcontainers.PostgreSql for integration tests (runs real PostgreSQL
    in Docker during CI)
  - This eliminates the test/prod database parity issue identified in the
    security review (previous architecture used SQLite for tests)
  - Critical inventory and checkout tests always run against PostgreSQL
  - Fast unit tests use mocked DbContext (InMemory provider is acceptable
    for non-critical tests only)
rationale: >
  xUnit over MSTest/NUnit: xUnit is the standard for modern .NET projects.
  Better extensibility (IClassFixture, ICollectionFixture), cleaner
  assertions, and better integration with CI tools.

  Testcontainers.PostgreSql: Running real PostgreSQL in CI eliminates
  the SQLite-vs-PostgreSQL behavioral differences that masked bugs in
  the previous architecture. Testcontainers starts a PostgreSQL container
  for the test run, ensuring identical behavior to production.

  API-based seeding for E2E: Testing through the API layer validates
  the full request/response cycle, authentication, and validation logic.
  Direct database access in E2E tests would bypass the API layer and
  miss integration bugs. Using `beforeAll()` for seeding ensures data
  is ready before tests run while keeping each test run isolated.

  Isolated test data: Unique ISBNs (appending timestamp), random UUIDs,
  and per-test customer accounts ensure tests don't interfere with each
  other. This eliminates flaky tests caused by shared data.

  Consolidated E2E location: Moving Playwright tests out of `src/OMFG.Web/e2e/`
  into `tests/OMFG.E2E.Tests/` follows the standard .NET convention of
  keeping test projects in a `tests/` directory at the solution root.
  This makes the test structure consistent regardless of the type of test.

  Coverage Target 80%: Pragmatic approach. Focus on the money-handling
  and inventory paths thoroughly. Framework and library code is tested
  by the framework's own test suite.

  npm audit in CI: Catches known vulnerabilities in npm dependencies
  before they reach production. Combined with exact version pinning
  (ADR-0003), this provides defense-in-depth for supply chain security.
consequences:
  - positive: Strong test coverage for critical paths (payment, inventory, orders)
  - positive: Testcontainers provides real PostgreSQL in CI — no DB parity surprises
  - positive: xUnit + WebApplicationFactory enables fast, reliable integration tests
  - positive: Angular CLI generates test stubs for all components automatically
  - positive: Playwright provides cross-browser E2E coverage for critical flows
  - positive: Isolated seed data prevents test flakiness from shared state
  - positive: API-based seeding in E2E tests validates the full API layer
  - positive: Consolidated E2E location improves project structure consistency
  - positive: npm audit in CI catches supply chain vulnerabilities
  - negative: Testcontainers requires Docker in CI (GitHub Actions supports this)
  - negative: Integration tests with real PostgreSQL are slower than in-memory
  - negative: Angular testing with TestBed can be verbose for simple components
  - negative: E2E tests require a running application and API seeding logic
  - negative: Flaky tests possible with Playwright (mitigated by retries and
    deterministic test data)
