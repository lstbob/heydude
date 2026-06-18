---
title: ADR-0007 — Authentication & Authorization
status: proposed
context: >
  OMFG Books needs authentication and authorization for two roles:
  ROLE_ADMIN (shop owner) and ROLE_CUSTOMER (registered buyers).
  Guest users (unauthenticated) can browse and checkout with payment
  method restrictions.

  Key requirements:
  - No self-registration — admin creates accounts for customers
  - Admin accounts are invite-only, created via CLI/seed
  - JWT-based auth for Angular SPA (stateless, bearer token pattern)
  - Refresh tokens must be stored securely (HttpOnly cookies)
  - Password hashing via ASP.NET Core Identity (PBKDF2, not Argon2id by default)
  - Global rate limiting: 100 req/min/IP unauthenticated, 200 req/min/user authenticated
  - Account lockout with progressive delay (not hard 15-min lockout)
  - Progressive delay: 1s after 3 failures, 5s after 5, 30s after 7
  - Admin accounts excluded from automated lockout
  - Password minimum length: 10 characters
  - Password requires: uppercase + lowercase + digit + non-alphanumeric
  - All security headers configured (CSP, HSTS, X-Frame-Options, etc.)
  - Email failure handling with Polly retries (2 retries with backoff) + admin resend button
  - MFA for admin accounts as post-MVP enhancement
decision: >
  ASP.NET Core Identity with JWT Bearer token authentication and HttpOnly
  cookie-based refresh tokens.

  Implementation Details:

  Identity Configuration:
  - Use IdentityUser<Guid> with GUID primary keys
  - Extend with custom fields: FullName, Role (via IdentityRole)
  - Roles: ROLE_ADMIN, ROLE_CUSTOMER
  - Email as username (UserManager.FindByEmailAsync)

  Password Hashing — PBKDF2 (NOT Argon2id):
  - ASP.NET Core Identity V3 uses **PBKDF2 with SHA-256** by default
  - The default `PasswordHasherCompatibilityMode.IdentityV3` does NOT
    implement Argon2id — this is a common misconception
  - Configuration (standard .NET 8 defaults):
    ```csharp
    services.Configure<PasswordHasherOptions>(options =>
    {
        options.CompatibilityMode = PasswordHasherCompatibilityMode.IdentityV3;
        options.IterationCount = 600_000; // .NET 8 default, NIST-recommended
    });
    ```
  - PBKDF2 with 600,000 iterations is NIST-approved (SP 800-132) and provides
    strong ASIC-resistance at this iteration count
  - **Argon2id alternative**: If Argon2id is required, use the third-party
    NuGet package `AspNetCore.Identity.Argon2id` pinned to a specific version.
    This is documented as a future enhancement, not MVP.
  - Rationale for NOT using Argon2id in MVP:
    - ASP.NET Core Identity does NOT ship with Argon2id built-in
    - Adding a third-party hasher introduces supply chain risk
    - PBKDF2 at 600K iterations meets all current security requirements
    - Migration path: implement custom IPasswordHasher<TUser> or swap package

  Password Policy:
  - Minimum length: **10 characters**
  - Requires: uppercase letter + lowercase letter + digit + non-alphanumeric character
  - Configured via ASP.NET Core Identity's PasswordOptions:
    ```csharp
    services.Configure<IdentityOptions>(options =>
    {
        options.Password.RequiredLength = 10;
        options.Password.RequireUppercase = true;
        options.Password.RequireLowercase = true;
        options.Password.RequireDigit = true;
        options.Password.RequireNonAlphanumeric = true;
        options.Password.RequiredUniqueChars = 4;
    });
    ```
  - These settings apply to all password changes and password-set token flows

  Account Lockout — Progressive Delay:
  - Replace hard 15-minute lockout with progressive artificial delay:
    - 0-2 failed attempts: no delay
    - 3-4 failed attempts: **1 second delay** before response
    - 5-6 failed attempts: **5 second delay** before response
    - 7+ failed attempts: **30 second delay** before response
  - Implemented as custom middleware or in the login endpoint:
    ```csharp
    var delay = failedAttempts switch
    {
        >= 7 => TimeSpan.FromSeconds(30),
        >= 5 => TimeSpan.FromSeconds(5),
        >= 3 => TimeSpan.FromSeconds(1),
        _ => TimeSpan.Zero
    };
    await Task.Delay(delay);
    ```
  - Failed attempts are tracked per-user in the database (Identity's
    `AccessFailedCount` column) and reset on successful login
  - **Admin accounts excluded from automated lockout**: Admin login failures
    are logged and alerted but never delay or lock the admin out.
    Admin accounts have a secondary recovery path (CLI password reset).
  - Rationale: Progressive delay frustrates brute-force attacks without
    enabling a DoS vector against known accounts. An attacker cannot lock
    out a legitimate user by repeatedly failing login. Admin exclusion
    prevents business-critical account denial of service.

  JWT Configuration:
  - Access token: **15-minute lifetime** (short-lived)
  - Refresh token: **7-day lifetime**, rotatable
  - Access token stored in **Angular service memory** (not localStorage)
  - JWT signing key: 256-bit random key, stored in environment variable
  - Claims: sub (user ID), email, role, name
  - Angular auth interceptor attaches JWT as Bearer token in Authorization header
  - Since JWT is in header (not cookie), there is NO CSRF vulnerability

  Refresh Token Flow — HttpOnly Cookie Storage:
  - **Access token**: Stored in Angular service memory (volatile)
  - **Refresh token**: Stored in **HttpOnly, Secure, SameSite=Strict cookie**
  - POST /api/auth/login → sets `Set-Cookie` header for refresh token +
    returns `{ accessToken, expiresIn }` in response body
  - POST /api/auth/refresh → reads refresh token from cookie, validates,
    issues new access token and rotates refresh token
  - Angular `AuthInterceptor` uses `withCredentials: true` for cookie
    transmission on the refresh endpoint
  - Cookie configuration:
    ```csharp
    var cookieOptions = new CookieOptions
    {
        HttpOnly = true,       // Not accessible via JavaScript
        Secure = true,         // HTTPS only
        SameSite = SameSiteMode.Strict, // Not sent on cross-site requests
        Path = "/api/auth",    // Scoped to auth endpoints only
        MaxAge = TimeSpan.FromDays(7)
    };
    Response.Cookies.Append("refresh_token", refreshToken, cookieOptions);
    ```
  - Refresh tokens stored in database with RevokedAt, ExpiresAt, and rotation tracking
  - Refresh token rotation: old token revoked when new one is issued
  - Angular interceptor: on 401 → attempt refresh via cookie → retry original request
  - If refresh fails → redirect to login (clear in-memory access token)
  - This approach prevents XSS from stealing refresh tokens (HttpOnly cookie)
    while keeping access tokens in memory (short-lived, no persistence risk)

  Account Creation (Admin-Only):
  - Admin creates user via admin panel or .NET CLI command
  - System generates a password-set token (not temporary password)
  - Customer receives email with a secure link to set their own password
  - No registration endpoint exposed
  - Password-set tokens expire after 24 hours
  - If temporary passwords are used as fallback: generate via cryptographic
    random (minimum 32 bytes), expire after 24 hours, force change on first login

  Rate Limiting (Global):
  - ASP.NET Core Rate Limiting middleware (.NET 7+ built-in)
  - Three-tier policy:
    - Unauthenticated: **100 requests per minute per IP**
      (applied globally to all endpoints)
    - Authenticated: **200 requests per minute per user**
      (identified by JWT sub claim)
    - Stripe checkout initiation: **5 requests per minute per user**
      (POST /api/checkout/stripe — prevents payment endpoint abuse)
  - Login endpoint: 5 requests per minute per IP (separate policy)
  - Webhook endpoint: 10 requests per minute per IP (lower limit for async processing)
  - Rate limit exceeded → 429 Too Many Requests with Retry-After header
  - Implemented via `app.UseRateLimiter()` with partitioned policies

  Security Headers (Applied by Middleware):
  All security headers are applied via a dedicated middleware class
  `SecurityHeadersMiddleware` registered at the top of the pipeline:

  ```csharp
  public class SecurityHeadersMiddleware
  {
      private readonly RequestDelegate _next;

      public SecurityHeadersMiddleware(RequestDelegate next) => _next = next;

      public async Task InvokeAsync(HttpContext context)
      {
          var headers = context.Response.Headers;

          // HSTS — Strict Transport Security
          headers["Strict-Transport-Security"] =
              "max-age=31536000; includeSubDomains";

          // Prevent MIME type sniffing
          headers["X-Content-Type-Options"] = "nosniff";

          // Prevent clickjacking
          headers["X-Frame-Options"] = "DENY";

          // Referrer policy
          headers["Referrer-Policy"] =
              "strict-origin-when-cross-origin";

          // Content Security Policy — restrictive but functional
          headers["Content-Security-Policy"] =
              "default-src 'self'; " +
              "script-src 'self'; " +
              "style-src 'self' 'unsafe-inline'; " +
              "img-src 'self' https: data:; " +
              "font-src 'self'; " +
              "connect-src 'self'; " +
              "frame-src 'self' https://checkout.stripe.com; " +
              "frame-ancestors 'none'; " +
              "base-uri 'self'; " +
              "form-action 'self';";

          await _next(context);
      }
  }
  ```

  Note on CSP: `style-src 'unsafe-inline'` is required for Angular's
  component styles. `frame-src https://checkout.stripe.com` allows Stripe
  Checkout redirect. CSP should be reviewed and tightened post-MVP.

  Email Failure Handling:
  - Email service uses **Polly** for retry with exponential backoff:
    ```csharp
    var retryPolicy = Policy
        .Handle<Exception>()
        .WaitAndRetryAsync(
            2, // 2 retries
            attempt => TimeSpan.FromMilliseconds(100 * Math.Pow(2, attempt)),
            onRetry: (exception, delay, attempt, context) =>
            {
                _logger.LogWarning(exception,
                    "Email send failed (attempt {Attempt}), retrying in {Delay}ms",
                    attempt, delay.TotalMilliseconds);
            });
    ```
  - After 2 retries, the failure is logged and not retried automatically
  - Admin dashboard shows a **"Resend" button** for failed email notifications
    (order confirmation, status update, password-set emails)
  - All email send attempts (success and failure) are logged with:
    recipient, email type, timestamp, attempt count, and error details
  - Email failures are non-blocking — the API response does not depend on
    email delivery success

  Angular Integration:
  - AuthService manages user state (BehaviorSubject<User | null>)
  - AuthInterceptor attaches JWT to every API request
  - AuthInterceptor uses `withCredentials: true` for refresh token cookie
  - AuthGuard (CanActivate) protects admin/authenticated routes
  - Login page redirects to Angular route (not server-rendered)
  - Access token in memory (not localStorage) — lost on tab close, re-obtained via
    refresh token cookie on next load if cookie still valid

  MFA:
  - Post-MVP enhancement. Not in initial scope.
  - Documented as planned improvement for admin accounts.
  - Interim protections: rate limiting, progressive delay, IP-based monitoring,
    admin-excluded lockout, separate admin recovery path.
  - TOTP-based MFA recommended (ASP.NET Core Identity supports it).
rationale: >
  ASP.NET Core Identity: Battle-tested authentication framework from
  Microsoft. Provides user management, password hashing, role management,
  account lockout, and security stamp out of the box.

  PBKDF2 over Argon2id (MVP): ASP.NET Core Identity does NOT ship with
  Argon2id. The IdentityV3 compatibility mode uses PBKDF2 with SHA-256.
  At 600,000 iterations (the .NET 8 default), PBKDF2 provides robust
  protection against GPU/ASIC attacks and is NIST-approved. Adding a
  third-party Argon2id package introduces supply chain risk and
  maintenance burden. PBKDF2 at this iteration count is the pragmatic
  choice for MVP. If stronger hashing is needed post-MVP, a custom
  IPasswordHasher<TUser> can be implemented without changing the Identity
  framework. This addresses the misdocumentation finding.

  Progressive Lockout over Hard Lockout: A hard 15-minute lockout after
  10 failed attempts creates a DoS vector — an attacker can lock out a
  known account perpetually by making 10 attempts every 15 minutes.
  Progressive delay frustrates brute force attempts without enabling
  account denial of service. Admin accounts are excluded entirely to
  prevent business-critical lockout. This addresses CWE-645 (Overly
  Restrictive Account Lockout Mechanism) and the MEDIUM DoS finding.

  HttpOnly Cookie for Refresh Token: Stores the refresh token out of
  reach of JavaScript (XSS protection). The SameSite=Strict attribute
  prevents CSRF on the refresh endpoint. The Path restriction to /api/auth
  limits the cookie's scope. This is the most secure pattern for SPA
  refresh token storage without requiring a BFF (backend-for-frontend)
  pattern. This addresses CWE-522 (Insufficiently Protected Credentials).

  Security Headers Middleware: Centralizing all security headers in a
  single middleware ensures consistent application to all responses.
  HSTS prevents downgrade attacks, X-Content-Type-Options prevents MIME
  sniffing, X-Frame-Options prevents clickjacking, Referrer-Policy controls
  referrer leakage, and CSP provides defense-in-depth against XSS.

  Global Rate Limiting: Three-tier rate limiting prevents abuse at
  different levels. The Stripe checkout endpoint has a particularly low
  limit (5 req/min/user) to prevent payment endpoint abuse or accidental
  duplicate charges. Rate limiting is built into ASP.NET Core (.NET 7+)
  with no additional dependencies.

  Email Polly Retries: Transient email failures (SMTP timeout, rate
  limiting by email provider) are common. Two retries with exponential
  backoff handle the vast majority without manual intervention. After
  retries are exhausted, the admin "resend" button provides a manual
  recovery path without requiring code deployment.

  Password Policy (10+ chars, 4 character classes): NIST SP 800-63B
  recommends against composition rules for user-chosen passwords, but
  since admin creates accounts and sets initial password requirements,
  these rules ensure minimum entropy for system-generated password-set
  tokens and admin-created credentials.
consequences:
  - positive: JWT + Bearer auth eliminates CSRF concerns entirely
  - positive: ASP.NET Core Identity provides well-tested user management
  - positive: Refresh tokens in HttpOnly cookies resist XSS token theft
  - positive: Progressive lockout prevents DoS while still slowing brute force
  - positive: Admin accounts cannot be locked out by attackers
  - positive: PBKDF2 at 600K iterations is NIST-approved, no third-party hasher needed
  - positive: Global rate limiting prevents API abuse at multiple tiers
  - positive: Security headers provide defense-in-depth against common web attacks
  - positive: Email retries with Polly handle transient failures automatically
  - positive: Admin resend button provides recovery path for email failures
  - negative: Access token in memory requires re-login on tab close (mitigated by
    refresh token cookie — auto-refresh on next load)
  - negative: Refresh token management adds complexity (DB storage, rotation, cookies)
  - negative: PBKDF2 is slower to verify than Argon2id (acceptable trade-off at 600K iterations)
  - negative: Angular must handle token expiry gracefully (401 → refresh → retry)
  - negative: No MFA for MVP — admin accounts protected by progressive delay + rate limiting
  - negative: Password policy of 10+ chars with 4 classes may frustrate some users
    (mitigated by admin-created accounts with password-set links)
