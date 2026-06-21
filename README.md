# Inventory Reservation

Inventory Reservation is a Rails and PostgreSQL application that simulates a
commerce inventory reservation system. It tracks variant inventory by location
and supports reserving stock during checkout, committing successful purchases,
cancelling abandoned checkouts, and expiring stale reservations.

The project includes both a server-rendered Rails UI and a JSON API.

## Backend concepts

This project is intended as a practical Rails backend exercise covering:

- Rails MVC and conventional routing
- ActiveRecord models, associations, validations, and scopes
- PostgreSQL transactions and row-level locking
- Idempotency keys and database uniqueness constraints
- Concurrency-safe inventory reservation and oversell prevention
- Service objects with consistent result objects
- Reservation state transitions
- Background reservation expiration with ActiveJob
- A Rails-native HTML frontend
- A JSON API using the same application services
- RSpec, FactoryBot, request specs, service specs, and concurrency testing

## Tech stack

- Ruby 3.3
- Rails 8.1
- PostgreSQL 16
- Docker Compose
- RSpec
- FactoryBot

## Setup

Start PostgreSQL:

```sh
docker compose up -d
```

Install dependencies and prepare the application:

```sh
bundle install
bin/rails db:create db:migrate db:seed
```

Start Rails:

```sh
bin/rails server
```

Open [http://localhost:3000](http://localhost:3000). The seed data creates a
demo shop, a Ruby Hoodie product, two variants, two warehouse locations, and
inventory at each location.

## Tests

```sh
bundle exec rspec
```

The test suite includes a real PostgreSQL concurrency test. Ten threads compete
for five units of inventory, proving that exactly five reservations succeed and
inventory is not oversold.

## Lint

```sh
bundle exec rubocop
```

## Main workflows

- View inventory at `/inventory_items`
- Adjust available inventory through the Edit link on the inventory page
- Create a reservation at `/reservations/new`
- View reservations at `/reservations`
- Commit a reserved reservation from its detail page
- Cancel a reserved reservation from its detail page
- Expire due reservations manually:

```sh
bin/rails inventory:expire_reservations
```

Reservations expire 15 minutes after creation. `ExpireReservationsJob` wraps
the same expiration service for execution by ActiveJob.

The inventory edit page is an unauthenticated admin-like tool intended only for
local learning. It is not production-grade inventory administration.

## JSON API

The reservation routes support JSON through the `Accept: application/json` and
`Content-Type: application/json` headers.

Replace the example IDs with IDs from your local database.

### Create a reservation

```sh
curl --request POST http://localhost:3000/reservations \
  --header "Accept: application/json" \
  --header "Content-Type: application/json" \
  --header "Idempotency-Key: checkout-abc-123" \
  --data '{
    "reservation": {
      "shop_id": 1,
      "variant_id": 1,
      "location_id": 1,
      "quantity": 2
    }
  }'
```

A new reservation returns HTTP `201`. Repeating the request with the same shop
and idempotency key returns the original reservation with HTTP `200`. JSON
clients may send the key through the `Idempotency-Key` header, as above, or as
`reservation[idempotency_key]` in the request body. The body field takes
precedence when both are present.

### List reservations

```sh
curl --header "Accept: application/json" \
  "http://localhost:3000/reservations?status=reserved&limit=10&offset=0"
```

The index supports `status`, `shop_id`, `variant_id`, `location_id`, `limit`,
and `offset`. The default limit is 25 and the maximum is 100. Invalid status
values are ignored rather than returning an error.

### Show a reservation

```sh
curl --header "Accept: application/json" \
  http://localhost:3000/reservations/1
```

### Commit a reservation

```sh
curl --request POST \
  --header "Accept: application/json" \
  http://localhost:3000/reservations/1/commit
```

### Cancel a reservation

```sh
curl --request POST \
  --header "Accept: application/json" \
  http://localhost:3000/reservations/1/cancel
```

API failures use a consistent error shape:

```json
{
  "error": {
    "code": "insufficient_inventory",
    "message": "Not enough inventory is available for this reservation."
  }
}
```

Missing resources return `404`, request validation failures return `422`, and
invalid inventory states or reservation transitions return `409`.

## Data model

```text
Shop
  Product
    Variant
      InventoryItem
Location
Reservation
  ReservationAuditLog
```

- A shop owns products.
- A product has variants identified by SKU.
- An inventory item stores quantities for one variant at one location.
- A reservation references a shop, variant, and location.
- Audit logs record successful reservation lifecycle transitions.

## Reservation lifecycle

```text
reserved ──> committed
    │
    ├──────> cancelled
    │
    └──────> expired
```

- `reserved`: inventory is held temporarily during checkout.
- `committed`: checkout succeeded; held inventory became committed inventory.
- `cancelled`: checkout was abandoned and held inventory was released.
- `expired`: the deadline passed and held inventory was released.

Commit, cancel, and expiration operations are idempotent where appropriate.

## Concurrency strategy

Reservation creation runs inside a PostgreSQL transaction and locks the matching
`InventoryItem` row with `SELECT ... FOR UPDATE`. Only one transaction can run
the inventory check-and-update sequence for that row at a time.

After acquiring the lock, the service recalculates remaining inventory before
incrementing `reserved_quantity`. Concurrent requests therefore observe updates
in sequence rather than all reserving against the same stale quantity. This is
what prevents overselling.

Commit, cancel, and expiration services also lock reservation and inventory rows
before changing state or counters.

PostgreSQL check constraints enforce nonnegative counters, prevent reserved plus
committed inventory from exceeding available inventory, require positive
reservation quantities, and restrict persisted reservation statuses.

## Idempotency strategy

Reservation requests include an idempotency key scoped to a shop:

```text
[:shop_id, :idempotency_key]
```

A unique PostgreSQL index enforces this constraint. A duplicate request returns
the original reservation and does not reserve inventory again. The application
performs an early lookup for normal retries and also handles
`ActiveRecord::RecordNotUnique`, so the database constraint protects against
concurrent requests that race past the initial lookup.

## Production improvements

Potential next steps for a production system:

- Schedule expiration through Sidekiq, Solid Queue, cron, or a platform scheduler
- Add inventory and reservation metrics
- Add distributed tracing
- Use structured logging and correlation IDs
- Add authentication
- Add API rate limiting
- Enforce multi-tenant authorization
- Paginate inventory and reservation endpoints
- Build an operational admin dashboard
- Publish webhook or domain events for state transitions
- Add stronger immutable audit logs
