---
title: ADR-0003 — Frontend Strategy
status: proposed
context: >
  We need to build a user interface for OMFG Books. The application has:

  - Public-facing pages: catalog browsing, search, book detail, cart, checkout
  - Admin pages: product management, order management, customer management, inventory alerts
  - Interactive features: add to cart, search-as-you-type, stock alerts, admin dashboards
  - Team with existing Angular expertise

  Security considerations:
  - Cover image URLs must be validated to prevent SSRF attacks
  - Supply chain security for npm dependencies
  - No runtime CDN dependencies to minimize attack surface
decision: >
  Angular SPA (standalone components, latest stable) with TypeScript,
  consuming the ASP.NET Core Web API via REST.

  Frontend Architecture:
  - Angular standalone components (no NgModules)
  - Angular Router for client-side routing with lazy-loaded feature modules
  - Angular HttpClient for API communication
  - Angular Reactive Forms for complex form handling (checkout, admin CRUD)
  - Auth interceptor for attaching JWT tokens to API requests
  - Auth interceptor uses `withCredentials: true` for refresh token cookies
  - Route guards for protecting admin and customer-only pages
  - HTTP error interceptor for global error handling

  Guest Cart Storage:
  - Guest cart stored in **Angular localStorage as JSON**
  - Cart service serializes/deserializes from localStorage on init
  - Guest cart items are sent to the server via request body **only at checkout time**
  - No server-side session state for guests — JWT architecture stays truly stateless
  - If a guest logs in, local cart is merged into DB-backed cart via server API
  - Zero additional infrastructure cost (no Redis, no in-memory sessions)

  Component Tree (Conceptual):
  ```
  AppComponent
  ├── LayoutComponent
  │   ├── HeaderComponent (nav, cart badge, login/logout)
  │   └── FooterComponent
  ├── CatalogModule (lazy)
  │   ├── BookListComponent
  │   ├── BookDetailComponent
  │   ├── SearchComponent
  │   └── CategoryFilterComponent
  ├── CartModule (lazy)
  │   ├── CartListComponent
  │   └── CartItemComponent
  ├── CheckoutModule (lazy)
  │   ├── CheckoutFormComponent
  │   ├── PaymentMethodSelectorComponent
  │   └── OrderConfirmationComponent
  ├── AuthModule (lazy)
  │   ├── LoginComponent
  │   ├── ProfileComponent
  │   └── OrderHistoryComponent
  └── AdminModule (lazy, guarded)
      ├── AdminDashboardComponent
      ├── BookManagementComponent
      ├── OrderManagementComponent
      └── CustomerManagementComponent
  ```

  Styling:
  - Tailwind CSS via PostCSS (integrated with Angular build pipeline)
  - Shared design tokens (colors, spacing, typography) in tailwind.config.js
  - Responsive design for mobile + desktop

  State Management:
  - Angular services with RxJS for client-side state (cart, auth, current user)
  - No NgRx or complex state store needed at this scale — services + BehaviorSubject suffice
  - Server state fetched on demand and cached where appropriate

  Build & Development:
  - Angular CLI for development server, build, and test
  - Proxy configuration for development (angular.json proxy.conf.json)
  - Lazy-loaded feature modules for optimal initial bundle size
  - AOT compilation for production builds

  Security: Cover Image URL Validation:
  - Cover image URLs are stored as strings and rendered in <img> tags
  - Server-side validation on create/update:
    - Scheme MUST be HTTPS only (reject http://)
    - URL must resolve to a public IP address (reject private IP ranges:
      RFC 1918 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16, loopback 127.0.0.0/8,
      link-local 169.254.0.0/16, and cloud metadata IPs like 169.254.169.254)
    - Reject URLs containing internal hostnames (localhost, *.internal, etc.)
  - Images are rendered client-side via <img> tag — no server-side fetching
    for image processing. The browser enforces same-origin policy.
  - If server-side image processing is added later, implement a
    download-and-serve-local pattern with content hash verification
  - Validation implemented as a FluentValidation custom validator or
    data annotation attribute

  Security: Dependency Management:
  - All production npm packages pinned to **exact versions** in package.json
    (no caret ^ or tilde ~ ranges for production dependencies)
  - npm audit runs in CI pipeline on every push/PR
  - CI build fails if any HIGH or CRITICAL vulnerability is found
  - No runtime CDN dependencies — Angular bundles all dependencies at build time
  - If CDN dependencies are ever required, they MUST include Subresource
    Integrity (SRI) hash attributes
  - Dev dependencies (Angular CLI, TypeScript, etc.) may use semver ranges
    for tooling flexibility
  - Dependencies reviewed and updated quarterly with changelog review
rationale: >
  Angular Standalone Components: Angular 14+ standalone components eliminate
  NgModule boilerplate, making components self-contained and easier to reason
  about. This is the recommended approach for new Angular projects.

  Guest Cart in localStorage: Avoids server-side sessions entirely, keeping
  the JWT architecture stateless. No Redis or session middleware needed.
  The cart data is only transmitted to the server at checkout, minimizing
  network exposure. On login, a merge endpoint reconciles local cart with
  any server-side cart data.

  Cover Image Validation: The primary risk is SSRF via admin-entered image
  URLs. By validating HTTPS-only, rejecting private IP ranges, and rendering
  images client-side (not server-side), we eliminate the SSRF vector.
  This addresses CWE-918 (Server-Side Request Forgery).

  Dependency Pinning: Exact version pinning prevents supply chain attacks
  from auto-updated dependencies. Combined with npm audit in CI, this
  provides defense-in-depth against compromised packages. Angular's build
  tooling bundles all dependencies, so no runtime CDN calls are made,
  eliminating CDN compromise risk. This addresses CWE-829 (Inclusion of
  Functionality from Untrusted Control Sphere).

  Tailwind CSS: Utility-first CSS framework that speeds up UI development.
  Angular + Tailwind works well via PostCSS integration. No runtime overhead.

  No Complex State Management: At 1-2 orders/day and ~100 users/month,
  NgRx or similar would be over-engineering.

  Lazy Loading: Critical for keeping initial bundle size small. Admin
  pages, checkout, and order history can all be lazy-loaded.
consequences:
  - positive: Excellent developer experience with Angular CLI tooling
  - positive: Guest cart in localStorage keeps server stateless, saves ~$15/mo on Redis
  - positive: Image URL validation prevents SSRF via admin panel
  - positive: Exact version pinning + npm audit in CI improves supply chain security
  - positive: No runtime CDN dependencies eliminates CDN compromise risk
  - positive: Client-side rendering of cover images eliminates server-side SSRF vector
  - positive: Lazy loading keeps initial bundle under 200KB gzipped
  - negative: Two separate apps to maintain (frontend + backend)
  - negative: CORS configuration needed in development
  - negative: Build step required (npm install, ng build) — adds to CI time
  - negative: Guest cart in localStorage means cart lost if user clears browser data
  - negative: Merge logic needed when guest logs in with items in local cart
  - negative: Exact version pinning requires manual updates for patch releases
