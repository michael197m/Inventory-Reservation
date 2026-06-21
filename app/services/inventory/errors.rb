module Inventory
  module Errors
    # Shared constants prevent typo-based bugs while preserving stable public error strings.
    INSUFFICIENT_INVENTORY = "insufficient_inventory"
    INVENTORY_NOT_FOUND = "inventory_not_found"
    RESERVATION_NOT_FOUND = "reservation_not_found"
    RESERVATION_NOT_COMMITTABLE = "reservation_not_committable"
    RESERVATION_NOT_CANCELLABLE = "reservation_not_cancellable"
    INVENTORY_STATE_INVALID = "inventory_state_invalid"
    INVALID_QUANTITY = "invalid_quantity"
    IDEMPOTENCY_KEY_REQUIRED = "idempotency_key_required"
  end
end
