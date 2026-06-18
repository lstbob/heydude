Feature: Browse & Search Catalog
  As a customer
  I want to browse books by category and search by title or author
  So that I can find books I'm interested in

  Background:
    Given the catalog contains books in multiple categories
    And some books are archived
    And some books are out of stock

  @public
  Scenario: Browse all non-archived books with pagination
    When I request the catalog page with page 1 and page size 20
    Then I receive a paginated list of non-archived books
    And the response includes page number, page size, total count, and total pages

  @public
  Scenario: Search by title returns partial matches
    Given books titled "C# Programming" and "Java Programming" exist
    When I search for "programming"
    Then I see both "C# Programming" and "Java Programming" in results

  @public
  Scenario: Search by title is case-insensitive
    Given a book titled "Python Programming" exists
    When I search for "python"
    Then I see "Python Programming" in results

  @public
  Scenario: Search by author returns partial matches
    Given books authored by "John Smith" and "Jane Doe" exist
    When I search for "john"
    Then I see "John Smith" in results

  @public
  Scenario: Search by author is case-insensitive
    Given books authored by "JOHN SMITH" and "john doe" exist
    When I search for "john"
    Then I see both books in results

  @public
  Scenario: Search matches either title or author
    Given a book titled "Dragon Tales" by "Emily Author" exists
    And a book titled "Another Book" by "Dragon Writer" exists
    When I search for "dragon"
    Then I see both books in results

  @public
  Scenario: Non-matching search returns empty results
    Given at least one book exists in the catalog
    When I search for a non-existent term like "xyznonexistent"
    Then I receive an empty list with total count 0

  @public
  Scenario: Filter by category returns books in that category only
    Given "Fiction" category has 1 book and "Non-Fiction" category has 1 book
    When I filter by "Fiction" category
    Then I only see the "Fiction" book in results

  @public
  Scenario: Out-of-stock books are shown with "Out of Stock" status
    Given a book with stock quantity 0 exists
    When I browse the catalog
    Then that book appears in results
    And its stock status is "outOfStock"

  @public
  Scenario: Low-stock books are shown with "Low Stock" status
    Given a book with available quantity at or below its low stock threshold exists
    When I browse the catalog
    Then that book's stock status is "lowStock"

  @public
  Scenario: Well-stocked books are shown with "In Stock" status
    Given a book with available quantity above its low stock threshold exists
    When I browse the catalog
    Then that book's stock status is "inStock"

  @public
  Scenario: Archived books never appear in browse results
    Given an archived book exists
    When I browse the catalog
    Then I do not see the archived book in results

  @public
  Scenario Outline: Sort results by field and direction
    Given multiple books exist with different <field> values
    When I sort by <field> in <direction> order
    Then results are ordered by <field> in <direction> order

    Examples:
      | field  | direction |
      | title  | asc       |
      | title  | desc      |
      | price  | asc       |
      | price  | desc      |
      | author | asc       |
      | newest | asc       |

  @public
  Scenario: Pagination returns correct subset of results
    Given 5 books exist in the catalog
    When I request page 1 with page size 2
    Then I receive 2 books
    And hasNextPage is true
    And hasPreviousPage is false
    When I request page 2 with page size 2
    Then I receive 2 books
    And hasNextPage is true
    And hasPreviousPage is true
    When I request page 3 with page size 2
    Then I receive 1 book
    And hasNextPage is false
    And hasPreviousPage is true

  @public
  Scenario: Get book detail returns full information
    Given a book exists with a full description
    When I request its detail
    Then I receive the full description
    And all fields including title, author, ISBN, price, category, stock status, and dates

  @public
  Scenario: Get book detail for non-existent book returns 404
    Given no book with ID "00000000-0000-0000-0000-000000000000" exists
    When I request its detail
    Then I receive a 404 Not Found response

  @public
  Scenario: Get book detail for archived book returns 404
    Given an archived book exists
    When I request its detail
    Then I receive a 404 Not Found response

  @public
  Scenario: List categories returns all categories ordered by name
    Given categories "Zcience", "Arts", and "Biology" exist
    When I list all categories
    Then I receive all 3 categories ordered alphabetically: "Arts", "Biology", "Zcience"

  @public
  Scenario: All catalog endpoints are public
    When I access any catalog endpoint without authentication
    Then I receive a successful response (not 401 or 403)
