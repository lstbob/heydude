---
title: ADR-0006 — Payment Integration
status: proposed
context: >
  OMFG Books needs to support three payment methods:
  1. Card payment online (registered users only) — processed entirely via Stripe
  2. Pay-on-delivery (guests and registered) — cash at delivery
  3. In-store pickup (guests and registered) — pay at the physical shop

  Card data policies are strict: "No raw card numbers ever touch our servers
  or database." All card processing must go through Stripe.

  Critical security concerns:
  - Stripe webhooks arrive at-least-once — must be idempotent
  - Between order creation and webhook receipt (seconds to minutes),
    stock appears available — another buyer could order the last item
  - Stripe-Signature header must be validated and checked for null
  - Webhook endpoint must reject unauthenticated requests
decision: >
  Stripe Checkout for all online card payments, combined with Stripe
  Webhooks for payment confirmation. Implemented via Stripe.net SDK.

  Payment Flow Overview:

  1. Customer proceeds to checkout → selects payment method
  2. For Stripe: Angular calls .NET API → server creates order + reserves stock →
     then creates Stripe Checkout Session
  3. Angular redirects customer to Stripe's hosted checkout page
  4. Customer enters card details on Stripe's domain (PCI-compliant)
  5. Stripe redirects back to our site (success or cancel URL)
  6. Stripe webhook (checkout.session.completed) confirms payment
  7. On webhook: server converts reservation to actual decrement, marks order as paid
  8. Order confirmation page displayed in Angular

  Two-Phase Stock Reservation (Fixes Overselling Window):

  **Phase 1 — Order Creation (reserve stock):**
  - Add `reserved_quantity` column to Books table (integer, default 0)
  - On order placement, atomically reserve stock:
    ```sql
    UPDATE "Books"
    SET reserved_quantity = reserved_quantity + @quantity
    WHERE id = @bookId
      AND (stock_quantity - reserved_quantity) >= @quantity
    ```
  - If the UPDATE affects 0 rows, stock is insufficient — reject order
  - Order is created with status = "pending" and payment_status = "unpaid"
  - This prevents the overselling window: stock is reserved at order time

  **Phase 2 — Webhook Confirmed (decrement stock):**
  - On Stripe webhook `checkout.session.completed`:
    ```sql
    UPDATE "Books"
    SET stock_quantity = stock_quantity - @quantity,
        reserved_quantity = reserved_quantity - @quantity
    WHERE id = @bookId AND reserved_quantity >= @quantity
    ```
  - Order status updated to "confirmed", payment_status to "paid"

  **Phase 2a — Expired Reservation Cleanup:**
  - Background job (`ReservationCleanupJob.cs`, runs every 5 minutes)
  - Finds orders where:
    - payment_method = "stripe"
    - status = "pending"
    - placed_at < (now - 30 minutes)
    - no matching webhook received
  - Releases reserved stock:
    ```sql
    UPDATE "Books"
    SET reserved_quantity = reserved_quantity - @qty
    WHERE id = @bookId
    ```
  - Order status updated to "cancelled" with reason "payment_timeout"
  - Reservation timeout is generous (30 minutes) to handle legitimate delays

  **For Cash/Pickup Orders (no webhook):**
  - Phase 1 + Phase 2 combined: Decrement immediately on order placement
    ```sql
    UPDATE "Books"
    SET stock_quantity = stock_quantity - @quantity
    WHERE id = @bookId AND stock_quantity >= @quantity
    ```
  - No reservation needed — payment is collected off-system at delivery/pickup
  - Order status = "confirmed" immediately

  Stripe Integration Details:
  - StripeService class wrapping Stripe.net SDK calls
  - StripeWebhookController for webhook endpoint:
    - POST /api/webhooks/stripe
    - **Null guard**: Check `Request.Headers["Stripe-Signature"]` for null/empty
      before calling EventUtility.ConstructEvent(). Return 400 if missing.
    - Verify Stripe signature via EventUtility.ConstructEvent()
    - Process checkout.session.completed events
  - Webhook idempotency: Store processed Stripe event IDs in database
    with unique constraint. Skip re-processing duplicates.
  - Idempotency keys on Stripe API calls

  Conceptual Code — Webhook Handler with Null Guard:
  ```csharp
  public async Task<IActionResult> HandleWebhook()
  {
      // Read request body
      var json = await new StreamReader(HttpContext.Request.Body)
          .ReadToEndAsync();

      // SECURITY: Validate Stripe-Signature header exists
      if (!Request.Headers.TryGetValue("Stripe-Signature", out var signature)
          || string.IsNullOrEmpty(signature))
      {
          return BadRequest(new ProblemDetails
          {
              Status = 400,
              Title = "Missing Stripe-Signature header",
              Detail = "The Stripe-Signature header is required for webhook verification."
          });
      }

      // Verify Stripe signature (throws on invalid signature)
      var stripeEvent = EventUtility.ConstructEvent(
          json, signature, _webhookSecret);

      if (stripeEvent.Type == Events.CheckoutSessionCompleted)
      {
          var session = stripeEvent.Data.Object as Stripe.Checkout.Session;
          var eventId = stripeEvent.Id;

          // Idempotency check — unique constraint at DB level
          try
          {
              await _processedEvents.RecordAsync(eventId);
          }
          catch (DbUpdateException) // Unique constraint violation
          {
              return Ok(); // Already processed, safe to return 200
          }

          // Phase 2: Decrement reserved stock, mark order as paid
          await _checkoutService.ConfirmPaymentAsync(
              session.Metadata["order_id"]);
      }

      return Ok();
  }
  ```

  Stripe Event ID Idempotency:
  - Database table: ProcessedStripeEvents (EventId string PK, ProcessedAt timestamp)
  - **Unique constraint on EventId** — enforced at database level
  - Pattern: Attempt INSERT, catch unique constraint violation → skip
  - This is the recommended Stripe pattern for at-least-once delivery
  - This prevents duplicate order confirmations, duplicate emails, and
    duplicate stock decrements

  Transaction Safety:
  - Order creation + stock reservation is wrapped in an EF Core transaction
  - Stripe Checkout Session is only created AFTER the transaction commits
  - If the transaction fails, no Stripe session is created — no orphaned orders
  - Integration tests MUST verify that a database failure mid-checkout does NOT
    result in orphaned orders or phantom stock
  - The EF Core DbContext instance is scoped per HTTP request (default)

  Webhook Endpoint Security:
  - Endpoint: POST /api/webhooks/stripe
  - Authentication: Stripe signature verification only (not JWT-based)
  - IP restriction: If Stripe publishes IP ranges, restrict to those
  - Rate limiting: Lower rate limit on webhook endpoint (10 req/min/IP)
  - Logging: All webhook events logged with event type, ID, and processing result
  - Monitoring: Alert if webhook processing fails or event count is anomalous
rationale: >
  Two-Phase Reservation: The core problem is the time window between order
  creation and webhook confirmation (typically 1-30 seconds, but can be
  minutes). Without reservation, stock appears available during this window
  and another buyer can order the last item. By reserving stock at order
  time, we eliminate this window entirely. The reserved_quantity column
  tracks committed-but-unpaid stock. The background cleanup job prevents
  abandoned reservations from permanently reducing available stock.

  Webhook Idempotency via DB Unique Constraint: Stripe guarantees at-least-once
  delivery. Storing processed event IDs with a unique constraint prevents
  duplicate processing — the standard and recommended pattern. This addresses
  the HIGH-severity finding from the security review.

  Webhook Header Null Guard: If the Stripe-Signature header is missing (due
  to misconfiguration, proxy stripping headers, or direct access without
  Stripe), `EventUtility.ConstructEvent()` would either throw or behave
  unexpectedly. Explicitly checking for the header and returning 400 Bad
  Request prevents unhandled exceptions and provides a clear diagnostic.
  This is a defensive coding best practice.

  Immediate Decrement for Cash/Pickup: Since payment is collected off-system
  (at delivery or in-store), there's no webhook to wait for. Stock must be
  decremented immediately to prevent overselling. This is safe because
  cash/pickup orders don't have the Stripe timing uncertainty.

  Transaction Safety: Wrapping order creation + stock reservation in a single
  transaction ensures atomicity. If either operation fails, both roll back.
  The Stripe session is only created after commit, preventing the race
  condition where Stripe sends a webhook for an order that hasn't been
  persisted yet.
consequences:
  - positive: Minimal PCI compliance burden — card data never touches our servers
  - positive: Two-phase reservation eliminates overselling window entirely
  - positive: Reserved stock is automatically released after timeout (no stuck inventory)
  - positive: Webhook idempotency prevents duplicate order processing
  - positive: Stripe.net SDK is well-maintained and fully async
  - positive: Webhook header validation prevents unhandled exceptions
  - positive: Clear stock decrement timing based on payment method
  - negative: Additional complexity — reserved_quantity column, cleanup background job
  - negative: Background job adds operational consideration (must be running)
  - negative: Redirect to Stripe and back creates UX friction
  - negative: Webhook endpoint must be publicly accessible
  - negative: Local development needs Stripe CLI for webhook forwarding
  - negative: Stripe fees (~2.9% + $0.30) cut into margins
