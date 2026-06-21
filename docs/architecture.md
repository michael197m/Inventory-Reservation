# Inventory Reservation Architecture

## 1. Problem statement

Commerce checkouts need to hold inventory while a customer completes payment.
The hold must be temporary, retry-safe, and correct under concurrent demand.

This application models that problem in a Rails monolith backed by PostgreSQL.
It supports creating inventory reservations, committing successful checkouts,
cancelling abandoned checkouts, and expiring reservations that exceed their
deadline. The same domain services support both the HTML frontend and JSON API.

## 2. Key invariant

> Inventory must never be oversold.

For an inventory item:

```text
remaining_quantity =
  available_quantity - reserved_quantity - committed_quantity
```

A successful reservation must never make `remaining_quantity` negative.
Preserving this invariant under concurrent requests is the primary correctness
requirement. Request validation and application code help, but the decisive
mechanism is serialization through a PostgreSQL row lock.

## 3. Data model

```text
Shop
  └── Product
        └── Variant
              └── InventoryItem ── Location

Reservation ── Shop
            ├─ Variant
            ├─ Location
            └─ ReservationAuditLog
```

### Shop

Represents a merchant boundary. Products and reservation idempotency keys are
scoped to a shop.

### Product

Represents a merchant-facing product and belongs to a shop.

### Variant

Represents a purchasable SKU belonging to a product. SKU uniqueness is enforced
within a product.

### Location

Represents a warehouse or fulfillment location.

### InventoryItem

Represents inventory for one variant at one location. A unique database index
on `(variant_id, location_id)` ensures that there is one authoritative counter
row for that pair.

It tracks:

- `available_quantity`: the total quantity managed by this record
- `reserved_quantity`: quantity held by active checkouts
- `committed_quantity`: quantity consumed by successful checkouts

### Reservation

Represents a temporary or finalized claim on inventory. It references the shop,
variant, and location and records quantity, status, expiration time, and an
idempotency key.

### ReservationAuditLog

Records successful lifecycle transitions with previous/new status, a message,
and JSON metadata. Audit writes occur in the same transaction as the inventory
and reservation changes, preventing partial history.

## 4. Reservation lifecycle

```text
reserved ──> committed
    │
    ├──────> cancelled
    │
    └──────> expired
```

- `reserved`: inventory is held while checkout is in progress.
- `committed`: checkout succeeded. Reserved quantity moves to committed.
- `cancelled`: checkout was abandoned or explicitly cancelled. Reserved
  quantity is released.
- `expired`: the deadline elapsed. Reserved quantity is released.

Committed, cancelled, and expired reservations are terminal in this design.
Commit and cancel operations are idempotent for their already-completed state.

## 5. Create reservation flow

1. Receive shop, variant, location, quantity, and idempotency key.
2. Validate quantity and idempotency key.
3. Look for an existing reservation with the same shop and idempotency key.
4. If found, return it without changing inventory.
5. Start a database transaction.
6. Lock the matching `InventoryItem` row with `SELECT ... FOR UPDATE`.
7. Recalculate remaining quantity from the locked row.
8. Reject the request if insufficient inventory remains.
9. Increment `reserved_quantity`.
10. Create the `reserved` reservation with a 15-minute expiration.
11. Commit both writes atomically.

The inventory increment and reservation insert succeed or fail together.

## 6. Commit flow

1. Start a transaction.
2. Lock the reservation row.
3. Recheck its status after acquiring the lock.
4. Return immediately if it is already committed.
5. Reject cancelled or expired reservations.
6. Lock the matching inventory row.
7. Verify that `reserved_quantity` can cover the reservation quantity.
8. Decrease `reserved_quantity`.
9. Increase `committed_quantity` by the same amount.
10. Mark the reservation `committed`.
11. Commit the transaction.

Locking the reservation first prevents two workers from applying the same state
transition twice.

## 7. Cancel flow

1. Start a transaction.
2. Lock the reservation row.
3. Recheck its status.
4. Return immediately if it is already cancelled.
5. Reject a committed reservation.
6. Treat an already expired reservation as complete because expiration should
   already have released inventory.
7. Lock the matching inventory row.
8. Verify that releasing the quantity cannot make `reserved_quantity` negative.
9. Decrease `reserved_quantity`.
10. Mark the reservation `cancelled`.
11. Commit the transaction.

## 8. Expiration flow

1. Query reservations that are still `reserved` and have `expires_at <= now`.
2. Process each candidate in its own transaction.
3. Lock the reservation row.
4. Skip it if another worker changed its status before the lock was acquired.
5. Lock the matching inventory row.
6. Verify that reserved inventory can be released safely.
7. Decrease `reserved_quantity`.
8. Mark the reservation `expired`.
9. Commit the transaction.
10. Record an error and continue if one candidate has invalid state.

Per-reservation transactions prevent one malformed record from blocking the
entire expiration batch.

## 9. Idempotency design

Retries are normal in distributed systems. Clients retry after timeouts,
connection resets, process crashes, and ambiguous responses. The server may
have committed a reservation even when the client never received the response.

Blindly processing a retry would reserve inventory twice. This application
requires an idempotency key and scopes it to the shop. A unique PostgreSQL index
on `(shop_id, idempotency_key)` establishes the source of truth.

The service uses two layers:

1. An early lookup handles normal retries efficiently.
2. The unique index handles concurrent requests that both miss the early lookup.

If concurrent inserts race, one succeeds and the other receives
`ActiveRecord::RecordNotUnique`. The losing request then loads and returns the
original reservation without reserving additional inventory.

## 10. Concurrency design

### Row-level locking

Reservation creation locks the inventory row before checking or changing its
counters. Requests for different inventory rows can proceed concurrently, while
requests for the same variant and location serialize.

### Why application checks are insufficient

Without a lock, two transactions can both read `remaining_quantity = 1`, both
decide that one unit is available, and both reserve it. Each request is locally
valid, but their combined result oversells inventory. This is a classic
time-of-check/time-of-use race.

The check must happen after acquiring the lock and inside the same transaction
as the update.

### Why database constraints matter

Locks protect counter transitions. Unique indexes and foreign keys protect
structural invariants:

- one inventory row per variant and location
- one reservation per shop and idempotency key
- valid references between domain records

Application validations improve error messages, but database constraints remain
authoritative under concurrency and across all writers. Check constraints
enforce nonnegative counters, prevent reserved plus committed inventory from
exceeding available inventory, require positive reservation quantities, and
restrict persisted reservation statuses.

The test suite exercises this directly: ten threads compete for five units, and
PostgreSQL permits exactly five successful reservations.

## 11. Failure cases

### Insufficient inventory

The locked inventory row has less remaining quantity than requested. The
service returns `insufficient_inventory`; neither counters nor reservations are
changed.

### Duplicate idempotency key

The original reservation is returned. The unique database index protects the
race where duplicate requests arrive simultaneously.

### Missing inventory

No inventory row exists for the variant and location. Creation returns
`inventory_not_found`.

### Invalid inventory state

A commit, cancel, or expiration would make `reserved_quantity` negative, or the
required inventory row is missing. The operation returns
`inventory_state_invalid` without applying a partial state transition. This
indicates data drift or a bug and should trigger operational investigation.

### Concurrent requests

Conflicting requests wait on PostgreSQL row locks. After acquiring a lock, each
request rechecks current state rather than trusting a stale pre-lock read.

## 12. Tradeoffs

### Rails monolith instead of microservices

The domain is small enough that a monolith keeps transactions local, deployment
simple, and consistency boundaries explicit. Splitting reservation and
inventory writes across services would introduce distributed transactions,
messaging, and more failure modes before they are justified.

### Synchronous reservation writes

Reservation creation is synchronous because checkout needs an immediate,
authoritative answer. This increases request latency under contention, but
provides a clear success or failure response and strong inventory correctness.

### In-process HTML frontend

Server-rendered ERB reuses controllers, validations, routes, and service objects
without requiring a separate frontend deployment. It is sufficient for an
operational learning UI.

### ActiveJob with simple queue integration

Expiration is exposed through ActiveJob and a Rake task. This keeps the domain
service independent of queue infrastructure. The Rails production configuration
uses Solid Queue, but recurring scheduling and operational retry policies are
intentionally not configured in this learning project.

## 13. What would change at Shopify scale

### Partitioning and ownership

- Shard or partition by shop, inventory item, or another stable ownership key.
- Keep all writes for one inventory counter within a strong consistency
  boundary.
- Route requests deterministically to the shard that owns the inventory row.

### Events and asynchronous integration

- Publish reservation lifecycle events asynchronously.
- Use a transactional outbox so database state and event publication cannot
  diverge.
- Require idempotent consumers because event delivery is typically at least
  once.
- Add a dead-letter queue and replay tooling for poison messages.

### Expiration at scale

- Partition expiration scans to avoid one global query and lock hotspot.
- Run bounded batch expiration jobs with stable ordering and checkpoints.
- Use multiple workers with lock-aware claiming such as `SKIP LOCKED`, where
  appropriate.

### Observability and operations

- Add distributed tracing across checkout, inventory, payment, and fulfillment.
- Track reservation success, insufficiency, contention, lock wait time,
  expiration lag, and invalid-state metrics.
- Alert on oversell indicators, inventory drift, job failures, and growing
  expiration backlogs.
- Emit structured logs with shop, inventory item, reservation, request, and
  idempotency identifiers.

### Platform controls

- Apply per-shop and per-client rate limits.
- Maintain immutable audit logs for inventory and reservation transitions.
- Add authorization at every tenant boundary.
- Provide reconciliation jobs that compare counters with reservation history.
- Define stronger consistency boundaries explicitly when inventory ownership
  spans regions or services.

At that scale, the core principle remains the same: identify the authoritative
owner of each inventory counter, serialize conflicting writes at that boundary,
and make every retry and asynchronous side effect idempotent.
