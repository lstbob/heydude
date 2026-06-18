---
title: ADR-0004 — Deployment Strategy
status: proposed
context: >
  OMFG Books (.NET + Angular) needs to be deployed and operated by a small
  team with a ~$100/month infrastructure budget. Requirements:

  - Automatic HTTPS (TLS 1.2+ with Let's Encrypt)
  - Managed PostgreSQL
  - Git-based deployment (push to deploy)
  - Daily automated backups
  - Easy redeployment and rollback
  - Minimal DevOps overhead
  - Serve both the .NET API and the Angular SPA
  - Cost under $100/month
  - Container runs as non-root user (security best practice)
  - Health checks with database connectivity verification
  - Proper CORS configuration per environment
  - Correct middleware ordering for SPA fallback
decision: >
  Railway as the primary platform with Docker-based deployment for the .NET
  API, and Angular bundled with the .NET app (single service).

  Architecture: Single Railway Service (Angular + .NET combined):
  - .NET app serves both the API and the Angular static files
  - Angular build output (dist/) is copied into the .NET container
  - .NET serves Angular via UseStaticFiles()
  - URL rewrite middleware handles client-side routing (all unknown paths → index.html)
  - Single Dockerfile, single service, single deploy — simplest ops

  Deployment Stack:
  - Docker multi-stage build (npm build → dotnet publish → runtime image)
  - Railway managed PostgreSQL (separate Railway service)
  - Health endpoint at /health with ASP.NET Core Health Checks middleware
  - Serilog JSON logging to stdout (collected by Railway logs)
  - Background job for Stripe reconciliation (IHostedService)

  Dockerfile Security — Non-Root User:
  - Final stage MUST add a non-root user and switch to it:
    ```dockerfile
    FROM mcr.microsoft.com/dotnet/aspnet:8.0 AS runtime
    WORKDIR /app
    # Create and switch to non-root user
    RUN adduser --disabled-password --gecos '' appuser
    USER appuser
    COPY --from=publish /app/publish .
    ENTRYPOINT ["dotnet", "OMFG.Api.dll"]
    ```
  - This prevents root-level container access if the application is compromised
  - The official ASP.NET runtime images support non-root operation
  - Read-only root filesystem enforced where possible

  Health Endpoint:
  - Use **ASP.NET Core Health Checks middleware**
  - Register `AddHealthChecks().AddNpgsql()` for database connectivity check
  - Endpoint: GET /health
  - Response format (minimal — no version info, no dependency details):
    ```json
    { "status": "Healthy" }
    ```
  - No authentication on /health (Railway needs to call it)
  - Configured with `WriteResponse` to return minimal JSON (no detailed report)
  - Detailed health data only available in development via /health/detailed
    (restricted by IWebHostEnvironment)

  CORS Configuration (Environment-Specific):
  - **Development**:
    - AllowOrigin: http://localhost:4200
    - AllowCredentials: true (needed for refresh token cookies)
    - AllowedMethods: GET, POST, PUT, PATCH, DELETE, OPTIONS
    - AllowedHeaders: Authorization, Content-Type, X-Requested-With
  - **Production (single container)**:
    - No CORS needed — Angular served from same origin as API
    - CORS middleware still loaded but policy allows same-origin only
  - **Production (separate domains, post-MVP)**:
    - Restrict to specific frontend domain
    - **Never** use AllowAnyOrigin() in production
    - AllowCredentials only with specific origins (not with AllowAnyOrigin)
  - Configuration loaded from appsettings.{Environment}.json

  SPA Fallback Middleware Ordering:
  The exact middleware registration order is critical:
  ```
  app.UseStaticFiles();                    // 1. Serve Angular static files
  app.UseRouting();                        // 2. Route matching
  app.UseCors();                           // 3. CORS (if needed)
  app.UseAuthentication();                 // 4. Auth
  app.UseAuthorization();                  // 5. Authorization
  app.UseEndpoints(endpoints =>            // 6. Map API controllers
  {
      endpoints.MapControllers();          //    API returns 404 JSON for unknown routes
  });
  app.UseFallback();                       // 7. SPA fallback — ONLY after all API routes
  ```
  The SPA fallback MUST come after `UseEndpoints()` so that:
  - Real API routes are matched first
  - Unknown API paths return 404 JSON (not index.html)
  - Only non-API, non-file routes are redirected to index.html for Angular routing
  - Static files (JS, CSS, images) are served before any routing

  CI/CD:
  - GitHub Actions: Run tests on every PR/push
  - On push to main: Run tests → Build Docker image → Deploy to Railway
  - Railway auto-deploys on push to main (simpler alternative)
  - Decision: Start with Railway GitHub integration (push → deploy).
    Add GitHub Actions CI pipeline later for test gating.

  Secrets Management:
  - All secrets injected via Railway environment variables
  - No secrets in .env files, Dockerfiles, or source code
  - Required secrets: Database connection string (with sslmode=require),
    Stripe secret key, Stripe webhook secret, JWT signing key, Email API key
  - Railway dashboard → Variables → Set all secrets
  - .env.example committed with placeholder values (never real secrets)
  - .env in .gitignore
  - Startup assertion validates all required env vars are present
  - ASPNETCORE_ENVIRONMENT must be "Production" in production (not "Development")

  Staging Environment:
  - Railway PR preview deploys for security-critical changes
  - For the MVP phase, production-only is acceptable given the low risk profile
  - Railway allows multiple environments with different variable sets
  - Budget permitting ($5/month), a staging environment is recommended before
    any major security or database change
  - Automated security header checks in CI (OWASP ZAP CLI or similar)

  Estimated Monthly Cost:
  - Railway web service: ~$5/month (512 MB RAM, shared CPU)
  - Railway PostgreSQL: ~$5/month (1 GB storage)
  - Custom domain (free with Railway)
  - Total: ~$10-15/month — well within $100/month infra budget
rationale: >
  Single Service Simplicity: Serving Angular static files from the .NET
  app eliminates CORS in production, reduces deployment complexity, and
  lowers cost.

  Non-Root User: If the .NET process is compromised via a vulnerability
  (RCE, deserialization, etc.), running as a non-root user prevents host
  escape attempts, file system manipulation, and persistence. The
  official ASP.NET images support this pattern. This addresses CWE-250
  (Execution with Unnecessary Privileges).

  Health Checks Middleware: ASP.NET Core's built-in health checks provide
  DB connectivity verification, which Railway uses for container health.
  The Npgsql health check pings PostgreSQL and reports healthy/unhealthy.
  Keeping the response minimal prevents information leakage (CWE-200).

  Environment-Specific CORS: In development, the Angular dev server runs
  on localhost:4200 requiring CORS with AllowCredentials for refresh token
  cookies. In production (single container), no CORS is needed since both
  frontend and backend are served from the same origin. Never using
  AllowAnyOrigin in production prevents cross-origin abuse.

  Middleware Order: The ASP.NET Core middleware pipeline executes in
  registration order. Static files must be served first (efficiency).
  API routes must be matched before the SPA fallback to ensure unknown
  API paths return proper 404 JSON responses instead of index.html.
  This ordering prevents Angular from swallowing API errors.

  Secrets via Environment Variables: Railway's dashboard provides encrypted
  environment variables. No secrets in source code. This is the industry
  standard pattern for PaaS deployments.
consequences:
  - positive: Single deployable artifact — one Docker image for the entire app
  - positive: No CORS in production (Angular served from same origin as API)
  - positive: Non-root user in container limits blast radius of exploits
  - positive: Health endpoint with DB connectivity check provides accurate status
  - positive: Push-to-deploy workflow matches small team velocity
  - positive: Cost is 10-15% of the $100/month infra budget
  - positive: Railway handles PostgreSQL backups, TLS, and maintenance
  - positive: Correct middleware ordering prevents SPA fallback swallowing API 404s
  - negative: Vendor lock-in to Railway (mitigated by Docker containerization)
  - negative: No staging environment initially for cost reasons
  - negative: Single service means API and frontend scale together
  - negative: No CDN for static assets (Angular files served by .NET)
  - negative: Non-root user may cause permission issues with some file operations
    (mitigated by using proper app directories)
