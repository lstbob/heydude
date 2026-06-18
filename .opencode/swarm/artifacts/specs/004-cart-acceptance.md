# Feature: Shopping Cart

## Background

Given the bookstore catalog has books with stock quantities
And a guest user or authenticated user can browse books

---

## Scenario: Guest adds books to cart (localStorage)

Given a guest user is browsing the catalog
When they click "Add to Cart" for "Dune" with quantity 2
Then the book is added to their localStorage cart
And the cart icon badge shows 2 items
And the cart subtotal is 39.98

When they add "1984" with quantity 1
Then the cart contains 2 items
And the total item count is 3
And the subtotal is 54.97

When they open the cart page
Then they see both items with their quantities and subtotals
And they see a message: "Your cart is saved on this device"

---

## Scenario: Guest updates quantity

Given a guest user has "Dune" (qty: 2) in their localStorage cart
When they change the quantity to 5
Then the cart is updated
And the subtotal recalculates to 99.95

When they set the quantity to 0
Then the item is removed from the cart

---

## Scenario: Guest clears cart

Given a guest user has 2 items in their localStorage cart
When they click "Clear Cart"
Then all items are removed
And the cart badge disappears
And the subtotal is 0

---

## Scenario: Authenticated user adds items to persistent cart

Given a logged-in user with an empty cart
When they call POST /api/cart/items with bookId = "Dune" and quantity = 2
Then the API returns 200 OK with the updated cart
And the cart contains "Dune" with quantity 2
And the subtotal is 39.98

When they add "Dune" again with quantity 1
Then the cart still has 1 item
And the quantity is now 3
And the subtotal is 59.97

---

## Scenario: Cannot add more than available stock

Given a book "Low Stock Book" has only 2 units in stock
When an authenticated user tries to add 5 units to their cart
Then the API returns 400 Bad Request
And the error message says "Only 2 units available"

When a guest user has 2 in their cart
And they try to add 2 more via the client
Then the client-side validator prevents exceeding stock
Or the merge/cart-update request caps the quantity at 2

---

## Scenario: Cannot add archived books to cart

Given "Archived Book" is archived (isArchived = true)
When a user tries to add "Archived Book" to their cart
Then the API returns 400 Bad Request
And the error message indicates the book is unavailable

---

## Scenario: Authenticated user updates quantity

Given a logged-in user has "Dune" (qty: 2) in their cart
When they call PUT /api/cart/items/{bookId} with quantity = 5
Then the API returns 200 OK with updated subtotal of 99.95

When they call PUT /api/cart/items/{bookId} with quantity = 0
Then the item is removed
And the cart is empty

---

## Scenario: Authenticated user removes an item

Given a logged-in user has "Dune" and "1984" in their cart
When they call DELETE /api/cart/items/{bookId} for "Dune"
Then the API returns 200 OK
And "Dune" is removed
And only "1984" remains in the cart
And the subtotal is recalculated

---

## Scenario: Authenticated user clears cart

Given a logged-in user has 3 items in their cart
When they call DELETE /api/cart
Then the API returns 204 No Content
And a subsequent GET /api/cart returns an empty cart

---

## Scenario: Cart merge on login

Given a guest user has items in their localStorage cart
And they were not logged in
When they log in
Then the client sends POST /api/cart/merge with the guest cart items
And the API merges the items into the user's persistent cart

---

## Scenario: Merge takes higher quantity for overlapping items

Given the user's persistent cart has "Dune" (qty: 1)
And the guest cart has "Dune" (qty: 3)
When the merge occurs
Then the resulting quantity is 3 (the higher value)

Given the user's persistent cart has "Dune" (qty: 5)
And the guest cart has "Dune" (qty: 2)
When the merge occurs
Then the resulting quantity is 5 (the higher value)

---

## Scenario: Merge caps quantity at available stock

Given a book has only 2 units in stock
And the guest cart has 10 units of that book
When the merge occurs
Then the quantity is capped at 2

---

## Scenario: Unauthenticated requests are rejected

Given no JWT token is provided
When the client sends any request to /api/cart
Then the API returns 401 Unauthorized

---

## Scenario: Book not found returns 404

Given a non-existent bookId
When a user tries to add it to their cart
Then the API returns 404 Not Found

---

## Scenario: Cart is scoped per user

Given User A has "Dune" in their cart
And User B has "1984" in their cart
When User A retrieves their cart
Then they only see "Dune"
And User B only sees "1984"

---

## Scenario: Cart persists across sessions (logged-in user)

Given a logged-in user adds items to their cart
And logs out
And logs back in
When they retrieve their cart
Then the previously added items are still present

---

## Scenario: Cart subtotal calculation

Given a cart contains:
  | Book       | Qty | Price  |
  |------------|-----|--------|
  | Dune       | 2   | 19.99  |
  | 1984       | 3   | 14.99  |
  | Low Stock  | 1   | 9.99   |
Then the subtotal is 2×19.99 + 3×14.99 + 1×9.99 = 94.94
And the item count is 2 + 3 + 1 = 6
