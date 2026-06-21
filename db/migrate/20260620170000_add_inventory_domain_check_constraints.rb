class AddInventoryDomainCheckConstraints < ActiveRecord::Migration[8.1]
  def change
    add_check_constraint :inventory_items,
                         "available_quantity >= 0",
                         name: "inventory_items_available_quantity_nonnegative"
    add_check_constraint :inventory_items,
                         "reserved_quantity >= 0",
                         name: "inventory_items_reserved_quantity_nonnegative"
    add_check_constraint :inventory_items,
                         "committed_quantity >= 0",
                         name: "inventory_items_committed_quantity_nonnegative"
    add_check_constraint :inventory_items,
                         "available_quantity >= reserved_quantity + committed_quantity",
                         name: "inventory_items_allocations_within_available"

    add_check_constraint :reservations,
                         "quantity > 0",
                         name: "reservations_quantity_positive"
    add_check_constraint :reservations,
                         "status IN ('reserved', 'committed', 'cancelled', 'expired')",
                         name: "reservations_status_valid"
    add_check_constraint :reservations,
                         "status <> 'reserved' OR expires_at IS NOT NULL",
                         name: "reservations_reserved_expires_at_present"
  end
end
