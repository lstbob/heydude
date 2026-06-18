---
title: ADR-0001 — Tech Stack
status: proposed
context: >
  We need to choose a web framework, programming language, and frontend
  strategy for OMFG Books — a small online bookstore built by a team with
  existing expertise in Angular and .NET. The system has ~100 users/month,
  1-2 orders/day, and a strict infrastructure budget of ~$100/month for
  hosting and ~$500/month total operations.

  Key requirements driving this decision:
  - Team expertise: existing Angular and .NET/C# engineers
  - REST API consumption by Angular SPA
  - Low infrastructure cost (must run efficiently on low-cost PaaS)
  - Admin panel for managing products, orders, and customers
  - Strong security defaults (JWT, CSRF protection, SQL injection prevention)
  - Entity Framework Core ORM for data access
  - Stripe payment integration via .NET SDK
  - Easy deployment with CI/CD
  - PostgreSQL database
decision: >
  ASP.NET Core Web API (.NET 8+) for the backend with Angular (standalone
  components, latest stable) for the frontend SPA.

  Backend Stack:
  - ASP.NET Core 8+ Web API with controllers
  - Entity Framework Core 8+ with Npgsql (PostgreSQL provider)
  - ASP.NET Core Identity for authentication
  - JWT bearer tokens for API authentication
  - Refresh tokens stored in HttpOnly, Secure, SameSite=Strict cookies
  - Stripe.net SDK for payment processing
  - Serilog for structured logging
  - FluentValidation for request validation
  - Swashbuckle/Scalar for API documentation (OpenAPI)
  - Polly for resilience (email retries, webhook handling)
  - ASP.NET Core Health Checks middleware for /health endpoint

  Frontend Stack:
  - Angular (latest stable, standalone components)
  - Angular Router for client-side routing
  - Angular HttpClient for API communication
  - Tailwind CSS for styling (via PostCSS)
  - Angular Reactive Forms for form handling
  - Auth HTTP interceptor for JWT token management (access token in memory)
  - withCredentials: true for refresh token cookie transmission
  - Guest cart stored in Angular localStorage (JSON), sent at checkout

  Testing Stack:
  - xUnit + Moq for .NET backend unit/integration tests
  - Jasmine + Karma (or Jest) for Angular unit tests
  - Playwright for end-to-end testing (single location: tests/OMFG.E2E.Tests/)
  - Testcontainers for PostgreSQL in CI integration tests

  Supporting Libraries:
  - MailKit or FluentEmail for email sending
  - Polly for retry policies and resilience
  - EF Core migrations for database schema management
  - AspNetCore.HealthChecks.Npgsql for database health checks
rationale: >
  Team Expertise: The primary decision driver. The team already has Angular
  and .NET engineers. Re-training on Django/Python would be costly and slow.

  ASP.NET Core: Mature, high-performance framework with excellent tooling
  (Visual Studio, Rider, CLI). Built-in dependency injection, logging,
  configuration, and middleware pipeline. OpenAPI/Swagger integration is
  first-class.

  Entity Framework Core: Mature ORM with PostgreSQL support via Npgsql.
  Supports migrations, LINQ queries, and complex mappings. The Npgsql
  provider is well-maintained and supports PostgreSQL-specific features.

  Angular: Mature SPA framework with strong typing (TypeScript), component
  model, dependency injection, routing, and HTTP client. Standalone
  components (Angular 14+) reduce boilerplate.

  JWT over Sessions: An Angular SPA communicates via REST API, making JWT
  the natural auth choice. Stateless tokens work well with SPAs and can be
  stored securely. Refresh tokens use HttpOnly cookies for XSS protection.

  Guest Cart in localStorage: Avoids server-side sessions entirely, keeping
  the JWT architecture truly stateless. No need for Redis or in-memory
  session state. Guest cart data is only transmitted to the server at
  checkout time, reducing attack surface.

  Cost: .NET applications run efficiently on low-cost VMs or PaaS.
  Angular's static files can be served via CDN or bundled with the .NET
  app, keeping hosting simple.
consequences:
  - positive: Team can start coding immediately with existing skills
  - positive: ASP.NET Core + Angular is a proven, well-documented stack
  - positive: OpenAPI docs generated automatically from .NET controllers
  - positive: Entity Framework Core provides type-safe database access with LINQ
  - positive: JWT auth is well-suited for SPA architecture — no CSRF concerns
  - positive: Angular CLI provides optimized production builds, lazy loading
  - positive: Guest cart in localStorage keeps server stateless, avoids Redis cost
  - positive: Refresh tokens in HttpOnly cookies resist XSS token theft
  - positive: Health Checks middleware provides DB connectivity verification
  - negative: Two separate apps (frontend + backend) means more code to maintain
  - negative: CORS configuration needed between Angular and .NET during dev
  - negative: Build step required for Angular (npm install, ng build)
  - negative: JWT tokens require refresh token logic and secure storage
  - negative: Guest cart in localStorage means cart lost if localStorage cleared
